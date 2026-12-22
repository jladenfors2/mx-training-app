import Foundation

/// Checks for what comes from another phone – a shared file or a live session. The sender decides
/// the content, so nothing in it is taken for granted.
enum Received {
    /// Dates and times the app can show and count with (2000–2100).
    private static let dates = Date(timeIntervalSince1970: 946_684_800)...Date(timeIntervalSince1970: 4_102_444_800)

    static func isPlausible(_ date: Date) -> Bool { dates.contains(date) }

    /// The session without photo names, GPS position and sharing state, which belong to the phone
    /// it came from, and without laps and weather that make no sense. `nil` if it can't be used at all.
    static func session(_ received: TrainingSession) -> TrainingSession? {
        var session = received
        guard isPlausible(session.date), session.finishedAt.map(isPlausible) ?? true else { return nil }
        session.live = nil
        session.riders = unique(session.riders)
        session.tracks = unique(session.tracks).map(track)
        guard !session.riders.isEmpty, !session.tracks.isEmpty else { return nil }
        session.runs = unique(session.runs).compactMap(run)

        session.site?.photoFileName = nil
        session.site?.latitude = nil
        session.site?.longitude = nil
        if let weather = session.site?.weather, !isPlausible(weather) { session.site?.weather = nil }
        return session
    }

    /// The track without the photo name, which belongs to the phone it came from.
    static func track(_ received: Track) -> Track {
        var track = received
        track.photoFileName = nil
        return track
    }

    private static func run(_ received: Run) -> Run? {
        var run = received
        guard isPlausible(run.start), run.end.map(isPlausible) ?? true else { return nil }
        let splits = (run.splits ?? []).filter(isPlausible)
        run.splits = splits.isEmpty ? nil : splits
        return run
    }

    private static func isPlausible(_ weather: WeatherInfo) -> Bool {
        (-100...100).contains(weather.temperature)
            && (0...10_000).contains(weather.precipitationLast24h)
            && (0...10_000).contains(weather.currentPrecipitation)
    }

    private static func unique<T: Identifiable>(_ items: [T]) -> [T] {
        var seen = Set<T.ID>()
        return items.filter { seen.insert($0.id).inserted }
    }
}
