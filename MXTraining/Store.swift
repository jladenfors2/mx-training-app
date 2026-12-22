import CoreLocation
import Foundation
import Observation

enum TimingEvent: Codable, Hashable {
    case started(UUID)
    case stopped(UUID)
    case dnf(UUID)
    case split(UUID)
    /// A lap was finished and the next one started at the same moment.
    case lap(finished: UUID, next: UUID)

    /// Whether the event concerns the run.
    func involves(_ runID: UUID) -> Bool {
        switch self {
        case .started(let id), .stopped(let id), .dnf(let id), .split(let id): id == runID
        case .lap(let finished, let next): finished == runID || next == runID
        }
    }
}

/// Holds all sessions and saves them locally as JSON in the app's Documents folder.
@MainActor
@Observable
final class Store {
    private(set) var sessions: [TrainingSession] = []
    private let fileURL: URL
    /// Called when a session shared live is deleted, so its iCloud sharing can be removed too.
    var onDeleteLive: ((LiveLink) -> Void)?

    init(fileURL: URL = URL.documentsDirectory.appending(path: "traningar.json")) {
        self.fileURL = fileURL
        load()
    }

    // MARK: - Sessions

    var activeSession: TrainingSession? { sessions.first { !$0.isFinished } }

    var finishedSessions: [TrainingSession] {
        sessions.filter(\.isFinished).sorted { $0.date > $1.date }
    }

    func session(_ id: UUID) -> TrainingSession? {
        sessions.first { $0.id == id }
    }

    func update(_ id: UUID, _ change: (inout TrainingSession) -> Void) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        change(&sessions[index])
        save()
    }

    /// - Parameters:
    ///   - riderIcons: icon per rider, key = the name's `normalizedKey`.
    ///   - trackNotes: description per track, key = the track name's `normalizedKey`.
    ///   - trackPhotos: saved photo (file name) per track, same key.
    func startSession(
        title: String,
        riderNames: [String],
        trackNames: [String],
        riderIcons: [String: RiderIcon] = [:],
        trackNotes: [String: String] = [:],
        trackPhotos: [String: String] = [:],
        site: SiteInfo? = nil,
        notes: String? = nil
    ) -> UUID {
        let session = TrainingSession(
            title: title.trimmed.isEmpty ? String(localized: "Session") : title.trimmed,
            date: .now,
            riders: riderNames.map { Rider(name: $0.trimmed, icon: riderIcons[$0.normalizedKey]) },
            tracks: trackNames.map {
                Track(
                    name: $0.trimmed,
                    notes: trackNotes[$0.normalizedKey]?.nilIfBlank,
                    photoFileName: trackPhotos[$0.normalizedKey]
                )
            },
            site: site,
            notes: notes?.nilIfBlank
        )
        sessions.append(session)
        save()
        return session.id
    }

    /// Finishes the session. Clocks that are still running are removed.
    func finish(_ id: UUID) {
        update(id) { session in
            session.runs.removeAll(where: \.isRunning)
            session.finishedAt = .now
        }
    }

    /// Replaces (or removes, with `nil`) the photo for a track. The old photo file is deleted.
    func setTrackPhoto(_ fileName: String?, track trackID: UUID, in sessionID: UUID) {
        update(sessionID) { session in
            guard let i = session.tracks.firstIndex(where: { $0.id == trackID }) else { return }
            if let old = session.tracks[i].photoFileName, old != fileName {
                PhotoStorage.delete(old)
            }
            session.tracks[i].photoFileName = fileName
        }
    }

    func setTrackNotes(_ notes: String, track trackID: UUID, in sessionID: UUID) {
        update(sessionID) { session in
            guard let i = session.tracks.firstIndex(where: { $0.id == trackID }) else { return }
            session.tracks[i].notes = notes.isEmpty ? nil : notes
        }
    }

    /// Saves a session shared from another phone. If it already exists it is replaced
    /// (e.g. when someone shares again after more laps), but your own photos are kept.
    @discardableResult
    func importSession(_ shared: TrainingSession) -> UUID {
        var session = shared
        if session.finishedAt == nil { session.finishedAt = .now }
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            let existing = sessions[index]
            if session.site != nil {
                session.site?.photoFileName = existing.site?.photoFileName
                session.site?.latitude = existing.site?.latitude
                session.site?.longitude = existing.site?.longitude
            }
            for i in session.tracks.indices {
                session.tracks[i].photoFileName = existing.tracks.first { $0.id == session.tracks[i].id }?.photoFileName
            }
            sessions[index] = session
        } else {
            sessions.append(session)
        }
        save()
        return session.id
    }

    func delete(_ id: UUID) {
        if let session = session(id) {
            let photos = [session.site?.photoFileName] + session.tracks.map(\.photoFileName)
            photos.compactMap { $0 }.forEach(PhotoStorage.delete)
            if let live = session.live { onDeleteLive?(live) }
        }
        sessions.removeAll { $0.id == id }
        save()
    }

    // MARK: - Timing

    func startRun(rider: UUID, track: UUID, in sessionID: UUID, at date: Date) -> UUID {
        let run = Run(riderID: rider, trackID: track, start: date)
        update(sessionID) { $0.runs.append(run) }
        return run.id
    }

    func stopRun(_ runID: UUID, in sessionID: UUID, at date: Date) {
        update(sessionID) { session in
            guard let i = session.runs.firstIndex(where: { $0.id == runID }) else { return }
            session.runs[i].end = date
        }
    }

    /// Adds a split to a lap in progress.
    func addSplit(_ runID: UUID, in sessionID: UUID, at date: Date) {
        update(sessionID) { session in
            guard let i = session.runs.firstIndex(where: { $0.id == runID }), session.runs[i].isRunning else { return }
            session.runs[i].splits = (session.runs[i].splits ?? []) + [date]
        }
    }

    /// Finishes the lap in progress and starts the next one on the same track at the same moment.
    /// Returns the new run, or `nil` if the run isn't running.
    func lap(_ runID: UUID, in sessionID: UUID, at date: Date) -> UUID? {
        guard let run = session(sessionID)?.runs.first(where: { $0.id == runID && $0.isRunning }) else { return nil }
        let next = Run(riderID: run.riderID, trackID: run.trackID, start: date)
        update(sessionID) { session in
            guard let i = session.runs.firstIndex(where: { $0.id == runID }) else { return }
            session.runs[i].end = date
            session.runs.append(next)
        }
        return next.id
    }

    /// The rider did not finish the lap – saved as an attempt without a time.
    func markDNF(_ runID: UUID, in sessionID: UUID, at date: Date) {
        update(sessionID) { session in
            guard let i = session.runs.firstIndex(where: { $0.id == runID }) else { return }
            session.runs[i].end = date
            session.runs[i].dnf = true
        }
    }

    func setDNF(_ isDNF: Bool, for runID: UUID, in sessionID: UUID) {
        update(sessionID) { session in
            guard let i = session.runs.firstIndex(where: { $0.id == runID }) else { return }
            session.runs[i].dnf = isDNF ? true : nil
        }
    }

    func deleteRun(_ runID: UUID, in sessionID: UUID) {
        update(sessionID) { $0.runs.removeAll { $0.id == runID } }
    }

    func undo(_ event: TimingEvent, in sessionID: UUID) {
        switch event {
        case .started(let id):
            deleteRun(id, in: sessionID)
        case .stopped(let id), .dnf(let id):
            update(sessionID) { session in
                guard let i = session.runs.firstIndex(where: { $0.id == id }) else { return }
                session.runs[i].end = nil
                session.runs[i].dnf = nil
            }
        case .lap(let finished, let next):
            update(sessionID) { session in
                session.runs.removeAll { $0.id == next }
                guard let i = session.runs.firstIndex(where: { $0.id == finished }) else { return }
                session.runs[i].end = nil
                session.runs[i].dnf = nil
            }
        case .split(let id):
            update(sessionID) { session in
                guard let i = session.runs.firstIndex(where: { $0.id == id }) else { return }
                if session.runs[i].splits?.isEmpty == false { session.runs[i].splits?.removeLast() }
                if session.runs[i].splits?.isEmpty == true { session.runs[i].splits = nil }
            }
        }
    }

    // MARK: - Suggestions and comparisons

    /// Rider names from earlier sessions, most recent first.
    var knownRiderNames: [String] {
        uniqueNames(sessions.sorted { $0.date > $1.date }.flatMap { $0.riders.map(\.name) })
    }

    var knownTrackNames: [String] {
        uniqueNames(sessions.sorted { $0.date > $1.date }.flatMap { $0.tracks.map(\.name) })
    }

    /// The latest session within `meters` of the location – used to suggest the same tracks again.
    func nearestSession(latitude: Double, longitude: Double, within meters: Double = 500) -> TrainingSession? {
        let here = CLLocation(latitude: latitude, longitude: longitude)
        return sessions.sorted { $0.date > $1.date }.first { session in
            guard let lat = session.site?.latitude, let lon = session.site?.longitude else { return false }
            return CLLocation(latitude: lat, longitude: lon).distance(from: here) <= meters
        }
    }

    /// The icon the rider had last time, if the name exists in an earlier session.
    func knownIcon(for name: String) -> RiderIcon? {
        let key = name.normalizedKey
        return sessions.sorted { $0.date > $1.date }
            .lazy
            .compactMap { $0.riders.first { $0.name.normalizedKey == key } }
            .first?
            .displayIcon
    }

    /// Icon for a rider being added: the same as last time, otherwise one nobody else has.
    func suggestedIcon(for name: String, avoiding used: Set<RiderIcon>) -> RiderIcon {
        if let known = knownIcon(for: name) { return known }
        let all = RiderIcon.allCases
        let start = all.firstIndex(of: .fallback(for: name)) ?? 0
        return (0..<all.count).map { all[(start + $0) % all.count] }.first { !used.contains($0) }
            ?? .fallback(for: name)
    }

    func setIcon(_ icon: RiderIcon, rider riderID: UUID, in sessionID: UUID) {
        update(sessionID) { session in
            guard let i = session.riders.firstIndex(where: { $0.id == riderID }) else { return }
            session.riders[i].icon = icon
        }
    }

    struct HistoryEntry: Identifiable {
        let session: TrainingSession
        let stats: LapStats
        var id: UUID { session.id }
    }

    /// All sessions (oldest first) where the rider has laps on the track.
    /// Riders and tracks are matched by name.
    func history(riderName: String, trackName: String) -> [HistoryEntry] {
        let riderKey = riderName.normalizedKey
        let trackKey = trackName.normalizedKey
        return sessions.sorted { $0.date < $1.date }.compactMap { session in
            guard let rider = session.riders.first(where: { $0.name.normalizedKey == riderKey }),
                  let track = session.tracks.first(where: { $0.name.normalizedKey == trackKey })
            else { return nil }
            let stats = session.stats(rider: rider.id, track: track.id)
            return stats.count > 0 ? HistoryEntry(session: session, stats: stats) : nil
        }
    }

    /// The best time from the last time the rider rode the track before this session.
    func previousBest(riderName: String, trackName: String, before session: TrainingSession) -> TimeInterval? {
        history(riderName: riderName, trackName: trackName)
            .last { $0.session.id != session.id && $0.session.date < session.date }?
            .stats.best
    }

    private func uniqueNames(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert($0.normalizedKey).inserted }
    }

    // MARK: - Storage

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            sessions = try JSONDecoder().decode([TrainingSession].self, from: data)
            if assignMissingIcons() { save() }
        } catch {
            // Don't overwrite a file we can't read – move it aside.
            let backup = fileURL.deletingPathExtension().appendingPathExtension("corrupt-\(Int(Date.now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            print("Couldn't read the saved sessions: \(error)")
        }
    }

    /// Riders saved before icons existed get an icon: the same as before for the same name,
    /// otherwise one that nobody else in the session has. Returns `true` if anything changed.
    private func assignMissingIcons() -> Bool {
        var iconByName: [String: RiderIcon] = [:]
        var changed = false
        for index in sessions.indices.sorted(by: { sessions[$0].date < sessions[$1].date }) {
            var used = Set(sessions[index].riders.compactMap(\.icon))
            for r in sessions[index].riders.indices {
                let key = sessions[index].riders[r].name.normalizedKey
                if let icon = sessions[index].riders[r].icon {
                    iconByName[key] = icon
                    continue
                }
                let all = RiderIcon.allCases
                let start = all.firstIndex(of: .fallback(for: key)) ?? 0
                let icon = iconByName[key]
                    ?? (0..<all.count).map { all[(start + $0) % all.count] }.first { !used.contains($0) }
                    ?? .fallback(for: key)
                sessions[index].riders[r].icon = icon
                iconByName[key] = icon
                used.insert(icon)
                changed = true
            }
        }
        return changed
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(sessions)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            print("Couldn't save the sessions: \(error)")
        }
    }
}
