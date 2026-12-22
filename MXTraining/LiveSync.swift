import CloudKit
import Foundation
import Observation
import OSLog

private let logger = Logger(subsystem: "se.ladenfors.mxtraining", category: "live")

/// Shares a running session live through the coach's iCloud: the session lives in a record zone
/// of its own, shared with anyone who has the link. Every tap is saved there as a `LiveEvent`
/// and every phone fetches the others' events every few seconds. Apple runs the server.
@MainActor
@Observable
final class LiveSync {
    static let shared = LiveSync()

    enum Status: Equatable {
        case syncing
        case synced(Date)
        case offline
    }

    enum LiveError: LocalizedError {
        case noICloudAccount
        case sessionMissing
        case shareFailed
        case notALiveSession
        /// iCloud said no – the technical reason is shown too, for troubleshooting.
        case iCloudRefused(String)

        var errorDescription: String? {
            switch self {
            case .iCloudRefused(let reason): String(localized: "iCloud refused to create the live link. Check that you are signed in to iCloud with iCloud Keychain turned on, and try again.") + "\n\n" + reason
            case .noICloudAccount: String(localized: "Sign in to iCloud in Settings to share sessions live.")
            case .sessionMissing: String(localized: "The session no longer exists")
            case .shareFailed: String(localized: "The live link couldn't be created. Check the internet connection and try again.")
            case .notALiveSession: String(localized: "The link isn't a live session from MX Training.")
            }
        }
    }

    /// Sync state per session, for the live badge.
    private(set) var status: [UUID: Status] = [:]
    /// A share link the user opened – picked up by the home screen.
    var pendingInvite: CKShare.Metadata?

    private let container = CKContainer(identifier: "iCloud.se.ladenfors.mxtraining")
    private var busy: Set<UUID> = []
    private var isRemovingShares = false

    private static let eventType = "LiveEvent"
    private static let sessionType = "LiveSession"
    private static let sessionRecordName = "session"

    /// This phone, so that its own events aren't applied twice.
    let deviceID: String = {
        if let id = UserDefaults.standard.string(forKey: "liveDeviceID") { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "liveDeviceID")
        return id
    }()

    // MARK: - Sharing

    /// Shares the session and returns the link. The same link is returned if it is already shared.
    func share(_ sessionID: UUID, store: Store) async throws -> URL {
        do {
            return try await createShare(sessionID, store: store)
        } catch let error as CKError {
            logger.error("Share failed: \(error, privacy: .public)")
            throw error.code == .notAuthenticated ? LiveError.noICloudAccount : LiveError.iCloudRefused(error.localizedDescription)
        }
    }

    private func createShare(_ sessionID: UUID, store: Store) async throws -> URL {
        guard let session = store.session(sessionID) else { throw LiveError.sessionMissing }
        if let url = session.live?.shareURL { return url }
        guard try await container.accountStatus() == .available else { throw LiveError.noICloudAccount }

        let db = container.privateCloudDatabase
        let zone = try await db.save(CKRecordZone(zoneName: "live-\(sessionID.uuidString)"))
        let record = CKRecord(recordType: Self.sessionType, recordID: CKRecord.ID(recordName: Self.sessionRecordName, zoneID: zone.zoneID))
        record["snapshot"] = try JSONEncoder().encode(session.liveSnapshot) as CKRecordValue
        let share = CKShare(recordZoneID: zone.zoneID)
        share[CKShare.SystemFieldKey.title] = session.title as CKRecordValue
        share.publicPermission = .readWrite

        let (results, _) = try await db.modifyRecords(saving: [record, share], deleting: [])
        guard case .success(let saved) = results[share.recordID], let url = (saved as? CKShare)?.url else {
            if case .failure(let error) = results[share.recordID] { logger.error("Share failed: \(error, privacy: .public)") }
            throw LiveError.shareFailed
        }
        store.update(sessionID) {
            $0.live = LiveLink(zoneName: zone.zoneID.zoneName, ownerName: zone.zoneID.ownerName, isOwner: true, shareURL: url)
        }
        status[sessionID] = .synced(.now)
        return url
    }

    /// Joins a shared session from a link the user opened. Returns the session's id.
    func join(_ metadata: CKShare.Metadata, store: Store) async throws -> UUID {
        let zoneID = metadata.share.recordID.zoneID
        // Joining again after deleting the session: the share must not be removed after all.
        pendingRemovals.removeAll { $0.zoneName == zoneID.zoneName && $0.ownerName == zoneID.ownerName }
        // The coach's own phones (same iCloud account) read the zone straight from the private database.
        let isOwner = metadata.participantRole == .owner
        if !isOwner {
            _ = try await container.accept(metadata)
        }
        let db = isOwner ? container.privateCloudDatabase : container.sharedCloudDatabase
        let record = try await db.record(for: CKRecord.ID(recordName: Self.sessionRecordName, zoneID: zoneID))
        guard let data = record["snapshot"] as? Data,
              let received = try? JSONDecoder().decode(TrainingSession.self, from: data),
              var session = Received.session(received)
        else { throw LiveError.notALiveSession }

        if store.session(session.id)?.live == nil {
            session.live = LiveLink(zoneName: zoneID.zoneName, ownerName: zoneID.ownerName, isOwner: isOwner, shareURL: metadata.share.url)
            store.addLiveSession(session)
        }
        await sync(session.id, store: store)
        return session.id
    }

    /// Joins from a link without going through the system – used to test on the simulator.
    func join(url: URL, store: Store) async throws -> UUID {
        let metadata = try await container.shareMetadata(for: url)
        return try await join(metadata, store: store)
    }

    /// Removes the session from iCloud when it is deleted on this phone. For the coach this ends the
    /// sharing for everyone (their own copies stay on their phones); for a helper it leaves the share.
    /// Without internet it is remembered and removed later, see `removePendingShares`.
    func removeShare(_ link: LiveLink) {
        pendingRemovals.append(PendingRemoval(zoneName: link.zoneName, ownerName: link.ownerName, isOwner: link.isOwner))
        removePendingShares()
    }

    /// Removes the shares of deleted sessions that are still in iCloud. Called when the app becomes active.
    func removePendingShares() {
        guard !isRemovingShares, !pendingRemovals.isEmpty else { return }
        isRemovingShares = true
        Task {
            defer { isRemovingShares = false }
            var tried = Set<PendingRemoval>()
            // One at a time from the current list, which can change while waiting.
            while let removal = pendingRemovals.first(where: { !tried.contains($0) }) {
                tried.insert(removal)
                if await remove(removal) { pendingRemovals.removeAll { $0 == removal } }
            }
        }
    }

    /// Returns `true` when the share is gone.
    private func remove(_ removal: PendingRemoval) async -> Bool {
        let zoneID = CKRecordZone.ID(zoneName: removal.zoneName, ownerName: removal.ownerName)
        let db = removal.isOwner ? container.privateCloudDatabase : container.sharedCloudDatabase
        do {
            try await db.deleteRecordZone(withID: zoneID)
            return true
        } catch let error as CKError where [.zoneNotFound, .userDeletedZone, .unknownItem].contains(error.code) {
            return true
        } catch {
            logger.error("Couldn't remove the live share: \(error, privacy: .public)")
            return false
        }
    }

    private struct PendingRemoval: Codable, Hashable {
        let zoneName: String
        let ownerName: String
        let isOwner: Bool
    }

    /// Kept between launches.
    private var pendingRemovals: [PendingRemoval] {
        get {
            UserDefaults.standard.data(forKey: "livePendingRemovals")
                .flatMap { try? JSONDecoder().decode([PendingRemoval].self, from: $0) } ?? []
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "livePendingRemovals") }
    }

    // MARK: - Events

    /// Records a tap made on this phone (already applied locally) and sends it.
    func publish(_ kind: LiveEvent.Kind, at date: Date = .now, in sessionID: UUID, store: Store) {
        guard store.session(sessionID)?.live != nil else { return }
        let event = LiveEvent(kind: kind, date: date, deviceID: deviceID)
        store.update(sessionID) {
            $0.live?.appliedEventIDs.insert(event.id)
            $0.live?.outbox.append(event)
        }
        Task { await sync(sessionID, store: store) }
    }

    /// Sends our waiting events and applies everyone else's. Safe to call often.
    func sync(_ sessionID: UUID, store: Store) async {
        guard let link = store.session(sessionID)?.live, !busy.contains(sessionID) else { return }
        busy.insert(sessionID)
        defer { busy.remove(sessionID) }
        if status[sessionID] == nil { status[sessionID] = .syncing }

        let zoneID = CKRecordZone.ID(zoneName: link.zoneName, ownerName: link.ownerName)
        let db = link.isOwner ? container.privateCloudDatabase : container.sharedCloudDatabase
        do {
            try await send(link.outbox, to: db, zoneID: zoneID, sessionID: sessionID, store: store)
            try await fetch(from: db, zoneID: zoneID, sessionID: sessionID, store: store)
            status[sessionID] = .synced(.now)
        } catch {
            logger.error("Live sync failed: \(error, privacy: .public)")
            status[sessionID] = .offline
        }
    }

    private func send(_ outbox: [LiveEvent], to db: CKDatabase, zoneID: CKRecordZone.ID, sessionID: UUID, store: Store) async throws {
        guard !outbox.isEmpty else { return }
        let records = try outbox.map { event in
            let record = CKRecord(recordType: Self.eventType, recordID: CKRecord.ID(recordName: event.id.uuidString, zoneID: zoneID))
            record["payload"] = try JSONEncoder().encode(event) as CKRecordValue
            record["date"] = event.date as CKRecordValue
            return record
        }
        let (results, _) = try await db.modifyRecords(saving: records, deleting: [], savePolicy: .allKeys, atomically: false)
        var sent = Set<UUID>()
        for (recordID, result) in results {
            switch result {
            case .success:
                if let id = UUID(uuidString: recordID.recordName) { sent.insert(id) }
            case .failure(let error as CKError) where error.code == .serverRecordChanged:
                // Already there from an earlier attempt.
                if let id = UUID(uuidString: recordID.recordName) { sent.insert(id) }
            case .failure(let error):
                logger.error("Event not sent: \(error, privacy: .public)")
            }
        }
        store.update(sessionID) { $0.live?.outbox.removeAll { sent.contains($0.id) } }
    }

    private func fetch(from db: CKDatabase, zoneID: CKRecordZone.ID, sessionID: UUID, store: Store) async throws {
        var token = store.session(sessionID)?.live?.changeToken.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        var events: [LiveEvent] = []
        var moreComing = true
        while moreComing {
            let changes: (modificationResultsByID: [CKRecord.ID: Result<CKDatabase.RecordZoneChange.Modification, Error>], deletions: [CKDatabase.RecordZoneChange.Deletion], changeToken: CKServerChangeToken, moreComing: Bool)
            do {
                changes = try await db.recordZoneChanges(inZoneWith: zoneID, since: token)
            } catch let error as CKError where error.code == .changeTokenExpired {
                token = nil
                continue
            }
            for result in changes.modificationResultsByID.values {
                guard case .success(let modification) = result,
                      modification.record.recordType == Self.eventType,
                      let data = modification.record["payload"] as? Data,
                      let event = try? JSONDecoder().decode(LiveEvent.self, from: data)
                else { continue }
                events.append(event)
            }
            token = changes.changeToken
            moreComing = changes.moreComing
        }
        store.applyLive(events, to: sessionID)
        let archived = token.flatMap { try? NSKeyedArchiver.archivedData(withRootObject: $0, requiringSecureCoding: true) }
        store.update(sessionID) { $0.live?.changeToken = archived }
    }
}

extension Store {
    /// Saves a session joined through a live link. An earlier copy is replaced.
    func addLiveSession(_ session: TrainingSession) {
        importSession(session)
        update(session.id) { $0.finishedAt = session.finishedAt }
    }
}
