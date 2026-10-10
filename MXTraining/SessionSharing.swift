import Foundation

/// Delning av en träning mellan telefoner som har MX Training: en läsbar text för alla
/// plus en `.mxtraining`-fil som appen kan öppna.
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
            case .notAnMXTrainingFile: String(localized: "Filen är ingen träning från MX Training.")
            case .newerVersion: String(localized: "Träningen är delad från en nyare version av MX Training. Uppdatera appen och försök igen.")
            }
        }
    }

    /// Träningen utan bilder, GPS-position och pågående varv.
    static func shareable(_ session: TrainingSession) -> TrainingSession {
        var copy = session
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
        return shareable(file.session)
    }

    /// Skriver delningsfilen till en temporär mapp.
    static func writeFile(for session: TrainingSession) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: session.exportFileName(extension: fileExtension))
        try encode(session).write(to: url, options: .atomic)
        return url
    }

    /// Läser en fil som öppnats från t.ex. Meddelanden eller Filer.
    static func read(_ url: URL) throws -> TrainingSession {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try decode(Data(contentsOf: url))
    }

    /// Läsbar sammanfattning för meddelandet – fungerar även för den som inte har appen.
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
                    // Bara DNF på banan.
                    let times = entry.stats.dnfCount > 1 ? " ×\(entry.stats.dnfCount)" : ""
                    lines.append("– \(entry.rider.name) DNF\(times)")
                    continue
                }
                var extra = [String(localized: "\(entry.stats.count) varv")]
                if entry.stats.dnfCount > 0 { extra.append("\(entry.stats.dnfCount) DNF") }
                lines.append("\(index + 1). \(entry.rider.name) \(TimeFormat.lap(best)) (\(extra.joined(separator: ", ")))")
            }
        }
        lines.append("")
        lines.append(String(localized: "Har du MX Training? Öppna den bifogade filen så sparas tiderna hos dig."))
        return lines.joined(separator: "\n")
    }
}
