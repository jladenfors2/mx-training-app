import Foundation

/// Sharing a session between phones that have MX Training: readable text for everyone
/// plus an `.mxtraining` file that the app can open.
enum SessionSharing {
    static let fileExtension = "mxtraining"
    static let format = "mxtraining-pass"

    struct SharedFile: Codable {
        var format: String
        var version: Int
        var sharedAt: Date
        var session: TrainingSession
    }

    enum ImportError: LocalizedError {
        case notAnMXTrainingFile
        case newerVersion

        var errorDescription: String? {
            switch self {
            case .notAnMXTrainingFile: String(localized: "The file is not a session from MX Training.")
            case .newerVersion: String(localized: "The session was shared from a newer version of MX Training. Update the app and try again.")
            }
        }
    }

    /// The session without photos, GPS location and laps in progress.
    static func shareable(_ session: TrainingSession) -> TrainingSession {
        var copy = session
        copy.live = nil
        copy.runs.removeAll(where: \.isRunning)
        if copy.finishedAt == nil { copy.finishedAt = .now }
        copy.site?.photoFileName = nil
        copy.site?.latitude = nil
        copy.site?.longitude = nil
        for i in copy.tracks.indices { copy.tracks[i].photoFileName = nil }
        return copy
    }

    static func encode(_ session: TrainingSession) throws -> Data {
        let file = SharedFile(format: format, version: 1, sharedAt: .now, session: shareable(session))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(file)
    }

    static func decode(_ data: Data) throws -> TrainingSession {
        guard let file = try? JSONDecoder().decode(SharedFile.self, from: data), file.format == format else {
            throw ImportError.notAnMXTrainingFile
        }
        guard file.version <= 1 else { throw ImportError.newerVersion }
        guard let session = Received.session(shareable(file.session)) else { throw ImportError.notAnMXTrainingFile }
        return session
    }

    /// Writes the share file to a temporary folder.
    static func writeFile(for session: TrainingSession) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: session.exportFileName(extension: fileExtension))
        try encode(session).write(to: url, options: .atomic)
        return url
    }

    /// Reads a file opened from e.g. Messages or Files.
    static func read(_ url: URL) throws -> TrainingSession {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try decode(Data(contentsOf: url))
    }

    /// Readable summary for the message – works for people who don't have the app too.
    static func summary(_ session: TrainingSession) -> String {
        var lines = ["🏁 \(session.title)"]
        var details = [session.date.formatted(.dateTime.day().month(.wide).year().locale(AppLanguage.locale))]
        if let place = session.site?.placeName { details.insert(place, at: 0) }
        if let weather = session.site?.weather { details.append("\(Int(weather.temperature.rounded()))°") }
        lines.append("📍 " + details.joined(separator: " · "))
        if !session.conditions.isEmpty {
            lines.append(session.conditions.map(\.label).joined(separator: " · "))
        }

        for track in session.tracks {
            let ranked = session.riders
                .map { (rider: $0, stats: session.stats(rider: $0.id, track: track.id)) }
                .filter { $0.stats.attempts > 0 }
                .sorted { ($0.stats.best ?? .infinity) < ($1.stats.best ?? .infinity) }
            guard !ranked.isEmpty else { continue }
            lines.append("")
            lines.append("▶︎ \(track.name)")
            for (index, entry) in ranked.enumerated() {
                guard let best = entry.stats.best else {
                    // Only DNF on this track.
                    let times = entry.stats.dnfCount > 1 ? " ×\(entry.stats.dnfCount)" : ""
                    lines.append("– \(entry.rider.name) DNF\(times)")
                    continue
                }
                var extra = [String(localized: "\(entry.stats.count) laps")]
                if entry.stats.dnfCount > 0 { extra.append("\(entry.stats.dnfCount) DNF") }
                lines.append("\(index + 1). \(entry.rider.name) \(TimeFormat.lap(best)) (\(extra.joined(separator: ", ")))")
            }
        }
        lines.append("")
        lines.append(String(localized: "Have MX Training? Open the attached file to save the times in your app."))
        return lines.joined(separator: "\n")
    }
}
