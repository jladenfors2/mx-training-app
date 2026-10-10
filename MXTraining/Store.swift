import CoreLocation
import Foundation
import Observation

enum TimingEvent {
    case started(UUID)
    case stopped(UUID)
    case dnf(UUID)
    case split(UUID)

    var runID: UUID {
        switch self {
        case .started(let id), .stopped(let id), .dnf(let id), .split(let id): id
        }
    }
}

/// Håller alla träningar och sparar dem lokalt som JSON i appens Documents-mapp.
@MainActor
@Observable
final class Store {
    private(set) var sessions: [TrainingSession] = []
    private let fileURL: URL

    init(fileURL: URL = URL.documentsDirectory.appending(path: "traningar.json")) {
        self.fileURL = fileURL
        load()
    }

    // MARK: - Träningar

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
    ///   - riderIcons: ikon per åkare, nyckel = `normalizedKey` för namnet.
    ///   - trackNotes: beskrivning per bana, nyckel = `normalizedKey` för banans namn.
    ///   - trackPhotos: sparad bild (filnamn) per bana, samma nyckel.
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
            title: title.trimmed.isEmpty ? String(localized: "Träning") : title.trimmed,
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

    /// Avslutar träningen. Klockor som fortfarande går tas bort.
    func finish(_ id: UUID) {
        update(id) { session in
            session.runs.removeAll(where: \.isRunning)
            session.finishedAt = .now
        }
    }

    /// Byter (eller tar bort, med `nil`) bilden för en bana. Den gamla bildfilen raderas.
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

    /// Sparar en träning som delats från en annan telefon. Finns den redan ersätts den
    /// (t.ex. när någon delar på nytt efter fler varv), men egna bilder behålls.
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
        }
        sessions.removeAll { $0.id == id }
        save()
    }

    // MARK: - Tidtagning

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

    /// Lägger till en mellantid på ett pågående varv.
    func addSplit(_ runID: UUID, in sessionID: UUID, at date: Date) {
        update(sessionID) { session in
            guard let i = session.runs.firstIndex(where: { $0.id == runID }), session.runs[i].isRunning else { return }
            session.runs[i].splits = (session.runs[i].splits ?? []) + [date]
        }
    }

    /// Åkaren bröt varvet – sparas som ett försök utan tid.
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
        case .split(let id):
            update(sessionID) { session in
                guard let i = session.runs.firstIndex(where: { $0.id == id }) else { return }
                session.runs[i].splits?.removeLast()
                if session.runs[i].splits?.isEmpty == true { session.runs[i].splits = nil }
            }
        }
    }

    // MARK: - Förslag och jämförelser

    /// Namn på åkare från tidigare träningar, senaste först.
    var knownRiderNames: [String] {
        uniqueNames(sessions.sorted { $0.date > $1.date }.flatMap { $0.riders.map(\.name) })
    }

    var knownTrackNames: [String] {
        uniqueNames(sessions.sorted { $0.date > $1.date }.flatMap { $0.tracks.map(\.name) })
    }

    /// Senaste träningen inom `meters` från positionen – används för att föreslå samma banor igen.
    func nearestSession(latitude: Double, longitude: Double, within meters: Double = 500) -> TrainingSession? {
        let here = CLLocation(latitude: latitude, longitude: longitude)
        return sessions.sorted { $0.date > $1.date }.first { session in
            guard let lat = session.site?.latitude, let lon = session.site?.longitude else { return false }
            return CLLocation(latitude: lat, longitude: lon).distance(from: here) <= meters
        }
    }

    /// Ikonen åkaren hade senast, om namnet finns i en tidigare träning.
    func knownIcon(for name: String) -> RiderIcon? {
        let key = name.normalizedKey
        return sessions.sorted { $0.date > $1.date }
            .lazy
            .compactMap { $0.riders.first { $0.name.normalizedKey == key } }
            .first?
            .displayIcon
    }

    /// Ikon för en åkare som läggs till: samma som förra gången, annars en som ingen annan har.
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

    /// Alla träningar (äldst först) där åkaren har körda varv på banan.
    /// Åkare och banor matchas på namn.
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

    /// Bästa tiden senast åkaren körde banan före den här träningen.
    func previousBest(riderName: String, trackName: String, before session: TrainingSession) -> TimeInterval? {
        history(riderName: riderName, trackName: trackName)
            .last { $0.session.id != session.id && $0.session.date < session.date }?
            .stats.best
    }

    private func uniqueNames(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.filter { seen.insert($0.normalizedKey).inserted }
    }

    // MARK: - Lagring

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            sessions = try JSONDecoder().decode([TrainingSession].self, from: data)
            if assignMissingIcons() { save() }
        } catch {
            // Skriv inte över en fil vi inte kan läsa – flytta undan den.
            let backup = fileURL.deletingPathExtension().appendingPathExtension("trasig-\(Int(Date.now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            print("Kunde inte läsa sparade träningar: \(error)")
        }
    }

    /// Åkare sparade innan ikoner fanns får en ikon: samma som tidigare för samma namn,
    /// annars en som ingen annan i träningen har. Returnerar `true` om något ändrades.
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
            print("Kunde inte spara träningar: \(error)")
        }
    }
}
