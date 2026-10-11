import CoreLocation
import Foundation

/// What has happened before at a place – input for the automatic description.
struct PlaceHistory {
    struct TrackRecord: Equatable {
        let trackName: String
        let riderName: String
        let time: TimeInterval
        let date: Date
    }

    let placeName: String?
    /// Earlier sessions at the place, most recent first.
    let visits: [TrainingSession]
    /// Best time per track at the place.
    let records: [TrackRecord]
    /// Riders who have ridden here most often (at least two sessions).
    let regulars: [(name: String, visits: Int)]

    var lastVisit: TrainingSession? { visits.first }
}

extension Store {
    /// Earlier (finished) sessions within `radius` metres – or with the same place name, e.g. shared sessions without a location.
    func placeHistory(
        latitude: Double?,
        longitude: Double?,
        placeName: String?,
        excluding sessionID: UUID? = nil,
        before date: Date = .now,
        radius: Double = 500
    ) -> PlaceHistory {
        let here = latitude.flatMap { lat in longitude.map { CLLocation(latitude: lat, longitude: $0) } }
        let placeKey = placeName?.nilIfBlank?.normalizedKey

        let visits = finishedSessions.filter { session in
            guard session.id != sessionID, session.date < date else { return false }
            if let here, let lat = session.site?.latitude, let lon = session.site?.longitude,
               CLLocation(latitude: lat, longitude: lon).distance(from: here) <= radius {
                return true
            }
            if let placeKey, session.site?.placeName?.normalizedKey == placeKey { return true }
            return false
        }

        // Track records: the fastest completed lap per track name.
        var best: [String: PlaceHistory.TrackRecord] = [:]
        var order: [String] = []
        for session in visits {
            for track in session.tracks {
                let key = track.name.normalizedKey
                if !order.contains(key) { order.append(key) }
                for rider in session.riders {
                    guard let time = session.stats(rider: rider.id, track: track.id).best else { continue }
                    if time < best[key]?.time ?? .infinity {
                        best[key] = .init(trackName: track.name, riderName: rider.name, time: time, date: session.date)
                    }
                }
            }
        }

        var riderVisits: [String: (name: String, count: Int)] = [:]
        for session in visits {
            for rider in session.riders where session.runs.contains(where: { $0.riderID == rider.id }) {
                riderVisits[rider.name.normalizedKey, default: (rider.name, 0)].count += 1
            }
        }
        let regulars = riderVisits.values
            .filter { $0.count >= 2 }
            .sorted { $0.count > $1.count }
            .prefix(3)
            .map { (name: $0.name, visits: $0.count) }

        return PlaceHistory(
            placeName: placeName?.nilIfBlank ?? visits.first?.site?.placeName,
            visits: visits,
            records: order.compactMap { best[$0] },
            regulars: Array(regulars)
        )
    }
}

extension Store {
    /// Writes the session description based on the place, earlier sessions and today's times –
    /// with Apple Intelligence if available, otherwise a template. Text the user wrote is not overwritten
    /// unless `overwrite` is set.
    func writeNotes(for id: UUID, overwrite: Bool = false) async {
        guard let session = session(id), overwrite || session.trimmedNotes == nil else { return }
        let history = placeHistory(
            latitude: session.site?.latitude,
            longitude: session.site?.longitude,
            placeName: session.site?.placeName,
            excluding: session.id,
            before: session.date
        )
        let today = NotesFacts.Today(conditions: Set(session.conditions), weather: session.site?.weather, session: session)
        var notes = NotesFacts.template(history: history, today: today)
        if AINotes.isAvailable, let written = await AINotes.write(facts: NotesFacts.lines(history: history, today: today)) {
            notes = written
        }
        update(id) { session in
            if overwrite || session.trimmedNotes == nil { session.notes = notes }
        }
    }
}

/// Builds the description – as a list of facts (for Apple Intelligence) and as finished text.
enum NotesFacts {
    struct Today {
        var conditions: Set<Condition>
        var weather: WeatherInfo?
        /// Today's session if it has times (e.g. when the description is rewritten afterwards).
        var session: TrainingSession?
    }

    /// Facts, one per line – everything that may be mentioned.
    static func lines(history: PlaceHistory, today: Today, now: Date = .now) -> [String] {
        var lines: [String] = []
        let place = history.placeName ?? String(localized: "this place")
        if let last = history.lastVisit {
            let number = history.visits.count + 1
            lines.append(String(localized: "This is session number \(number) at \(place). The previous session was \(relative(last.date, now: now)) (\(day(last.date)))."))
            let lastConditions = Condition.sorted(last.conditions).filter { $0 != .day && $0 != .evening }
            if !lastConditions.isEmpty {
                lines.append(String(localized: "Conditions last time: \(list(lastConditions.map(\.titleWord)))."))
            }
        } else {
            lines.append(String(localized: "This is the first session at \(place)."))
        }
        let todayConditions = Condition.sorted(today.conditions).filter { $0 != .day && $0 != .evening }
        if !todayConditions.isEmpty {
            lines.append(String(localized: "Conditions today: \(list(todayConditions.map(\.titleWord)))."))
        }
        if today.conditions.contains(.evening) {
            lines.append(String(localized: "The session is in the evening."))
        }
        if let weather = today.weather {
            lines.append(String(localized: "Weather today: \(weather.summary)."))
        }
        for record in history.records.prefix(4) {
            lines.append(String(localized: "Track record on \(record.trackName): \(TimeFormat.lap(record.time)) by \(record.riderName) (\(day(record.date)))."))
        }
        if !history.regulars.isEmpty {
            let names = history.regulars.map { String(localized: "\($0.name) (\($0.visits) sessions)") }
            lines.append(String(localized: "Most regular here: \(list(names))."))
        }
        if let session = today.session {
            for fastest in session.fastestPerTrack {
                let time = TimeFormat.lap(fastest.time)
                if let record = history.records.first(where: { $0.trackName.normalizedKey == fastest.track.name.normalizedKey }) {
                    let delta = TimeFormat.delta(fastest.time - record.time)
                    let recordTime = TimeFormat.lap(record.time)
                    lines.append(fastest.time < record.time
                        ? String(localized: "Today's fastest on \(fastest.track.name): \(fastest.rider.name) \(time), a new track record (\(delta) against \(recordTime)).")
                        : String(localized: "Today's fastest on \(fastest.track.name): \(fastest.rider.name) \(time), \(delta) off the track record."))
                } else {
                    lines.append(String(localized: "Today's fastest on \(fastest.track.name): \(fastest.rider.name) \(time)."))
                }
            }
        }
        return lines
    }

    /// Template text without AI – used when Apple Intelligence is unavailable or doesn't support the language.
    static func template(history: PlaceHistory, today: Today, now: Date = .now) -> String {
        var sentences: [String] = []
        let place = history.placeName

        if let last = history.lastVisit {
            let nth = ordinal(history.visits.count + 1)
            let when = relative(last.date, now: now)
            sentences.append(place.map { String(localized: "\(nth) session at \($0) – the last one was \(when).") }
                ?? String(localized: "\(nth) session – the last one was \(when)."))
        } else {
            sentences.append(place.map { String(localized: "First session at \($0)!") } ?? String(localized: "First session!"))
        }

        if let surface = surfaceDescription(today.conditions, weather: today.weather) {
            var sentence = String(localized: "Today: \(surface)")
            if let last = history.lastVisit {
                if today.conditions.contains(.wet) && last.conditions.contains(.dry) {
                    sentence += String(localized: ", last time it was dry")
                } else if today.conditions.contains(.dry) && last.conditions.contains(.wet) {
                    sentence += String(localized: ", last time it was wet")
                }
            }
            sentences.append(sentence + ".")
        }

        if let session = today.session, !session.fastestPerTrack.isEmpty {
            let parts = session.fastestPerTrack.map { fastest -> String in
                var part = "\(fastest.track.name) – \(fastest.rider.name) \(TimeFormat.lap(fastest.time))"
                if let record = history.records.first(where: { $0.trackName.normalizedKey == fastest.track.name.normalizedKey }),
                   fastest.time < record.time {
                    part += String(localized: " (new track record!)")
                }
                return part
            }
            sentences.append(String(localized: "Today's fastest: \(parts.joined(separator: ", "))."))
        } else if !history.records.isEmpty {
            let parts = history.records.prefix(3).map { "\($0.trackName) \(TimeFormat.lap($0.time)) (\($0.riderName))" }
            sentences.append(String(localized: "Track records to beat: \(parts.joined(separator: ", "))."))
        } else {
            sentences.append(String(localized: "Today's times become the track records to beat next time."))
        }

        if let top = history.regulars.first {
            sentences.append(String(localized: "Most regular here: \(top.name) with \(top.visits) sessions."))
        }
        return sentences.joined(separator: " ")
    }

    // MARK: - Helpers

    static func ordinal(_ n: Int) -> String {
        let words = [
            String(localized: "First"), String(localized: "Second"), String(localized: "Third"),
            String(localized: "Fourth"), String(localized: "Fifth"), String(localized: "Sixth"),
            String(localized: "Seventh"), String(localized: "Eighth"), String(localized: "Ninth"),
            String(localized: "Tenth"), String(localized: "Eleventh"), String(localized: "Twelfth"),
        ]
        return words.indices.contains(n - 1) ? words[n - 1] : String(localized: "\(n)th", comment: "Ordinal number, e.g. 13th")
    }

    static func relative(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ...0: return String(localized: "earlier today")
        case 1: return String(localized: "yesterday")
        case 2..<14: return String(localized: "\(days) days ago")
        case 14..<60: return String(localized: "\(days / 7) weeks ago")
        default: return String(localized: "\(days / 30) months ago")
        }
    }

    private static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale))
    }

    /// "a, b and c"
    static func list(_ items: [String]) -> String {
        items.formatted(.list(type: .and).locale(AppLanguage.locale))
    }

    /// "wet after 15 mm of rain and mud" / "dry, sand and jumps"
    private static func surfaceDescription(_ conditions: Set<Condition>, weather: WeatherInfo?) -> String? {
        var head: String?
        if conditions.contains(.wet) {
            let rain = weather.map { $0.precipitationLast24h.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale)) }
            head = rain.map { String(localized: "wet after \($0) mm of rain in the last 24 hours") } ?? Condition.wet.titleWord
        } else if conditions.contains(.dry) {
            head = Condition.dry.titleWord
        }
        let terrain = Condition.titleOrder
            .filter { conditions.contains($0) && ![.wet, .dry, .rain].contains($0) }
            .prefix(3)
            .map(\.titleWord)
        let parts = (head.map { [$0] } ?? []) + terrain
        guard !parts.isEmpty else { return nil }
        return list(parts)
    }
}
