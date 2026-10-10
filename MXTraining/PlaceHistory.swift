import CoreLocation
import Foundation

/// Vad som hänt tidigare på en plats – underlag för den automatiska beskrivningen.
struct PlaceHistory {
    struct TrackRecord: Equatable {
        let trackName: String
        let riderName: String
        let time: TimeInterval
        let date: Date
    }

    let placeName: String?
    /// Tidigare träningar på platsen, senaste först.
    let visits: [TrainingSession]
    /// Bästa tid per bana på platsen.
    let records: [TrackRecord]
    /// Åkare som kört här flest gånger (minst två pass).
    let regulars: [(name: String, visits: Int)]

    var lastVisit: TrainingSession? { visits.first }
}

extension Store {
    /// Tidigare (avslutade) träningar inom `radius` meter – eller med samma ortnamn, t.ex. delade träningar utan position.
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

        // Banrekord: snabbaste fullföljda varv per banans namn.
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
    /// Skriver träningens beskrivning utifrån platsen, tidigare pass och dagens tider –
    /// med Apple Intelligence om det finns, annars en färdig mall. Egen text skrivs inte över
    /// om inte `overwrite` är satt.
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

/// Bygger beskrivningen – som faktalista (till Apple Intelligence) och som färdig text.
enum NotesFacts {
    struct Today {
        var conditions: Set<Condition>
        var weather: WeatherInfo?
        /// Dagens träning om den har tider (t.ex. när beskrivningen skrivs om efteråt).
        var session: TrainingSession?
    }

    /// Fakta, en per rad – allt som får nämnas.
    static func lines(history: PlaceHistory, today: Today, now: Date = .now) -> [String] {
        var lines: [String] = []
        let place = history.placeName ?? String(localized: "platsen")
        if let last = history.lastVisit {
            let number = history.visits.count + 1
            lines.append(String(localized: "Det här är pass nummer \(number) i \(place). Senaste passet var \(relative(last.date, now: now)) (\(day(last.date)))."))
            let lastConditions = Condition.sorted(last.conditions).filter { $0 != .day && $0 != .evening }
            if !lastConditions.isEmpty {
                lines.append(String(localized: "Förhållanden förra gången: \(list(lastConditions.map(\.titleWord)))."))
            }
        } else {
            lines.append(String(localized: "Det här är första passet i \(place)."))
        }
        let todayConditions = Condition.sorted(today.conditions).filter { $0 != .day && $0 != .evening }
        if !todayConditions.isEmpty {
            lines.append(String(localized: "Förhållanden idag: \(list(todayConditions.map(\.titleWord)))."))
        }
        if today.conditions.contains(.evening) {
            lines.append(String(localized: "Passet körs på kvällen."))
        }
        if let weather = today.weather {
            lines.append(String(localized: "Väder idag: \(weather.summary)."))
        }
        for record in history.records.prefix(4) {
            lines.append(String(localized: "Banrekord på \(record.trackName): \(TimeFormat.lap(record.time)) av \(record.riderName) (\(day(record.date)))."))
        }
        if !history.regulars.isEmpty {
            let names = history.regulars.map { String(localized: "\($0.name) (\($0.visits) pass)") }
            lines.append(String(localized: "Flitigast här: \(list(names))."))
        }
        if let session = today.session {
            for fastest in session.fastestPerTrack {
                let time = TimeFormat.lap(fastest.time)
                if let record = history.records.first(where: { $0.trackName.normalizedKey == fastest.track.name.normalizedKey }) {
                    let delta = TimeFormat.delta(fastest.time - record.time)
                    let recordTime = TimeFormat.lap(record.time)
                    lines.append(fastest.time < record.time
                        ? String(localized: "Dagens snabbaste på \(fastest.track.name): \(fastest.rider.name) \(time), nytt banrekord (\(delta) mot \(recordTime)).")
                        : String(localized: "Dagens snabbaste på \(fastest.track.name): \(fastest.rider.name) \(time), \(delta) från banrekordet."))
                } else {
                    lines.append(String(localized: "Dagens snabbaste på \(fastest.track.name): \(fastest.rider.name) \(time)."))
                }
            }
        }
        return lines
    }

    /// Färdig text utan AI – används när Apple Intelligence inte finns eller inte kan språket.
    static func template(history: PlaceHistory, today: Today, now: Date = .now) -> String {
        var sentences: [String] = []
        let place = history.placeName

        if let last = history.lastVisit {
            let nth = ordinal(history.visits.count + 1)
            let when = relative(last.date, now: now)
            sentences.append(place.map { String(localized: "\(nth) passet i \($0) – senast \(when).") }
                ?? String(localized: "\(nth) passet – senast \(when)."))
        } else {
            sentences.append(place.map { String(localized: "Första passet i \($0)!") } ?? String(localized: "Första passet!"))
        }

        if let surface = surfaceDescription(today.conditions, weather: today.weather) {
            var sentence = String(localized: "Idag \(surface)")
            if let last = history.lastVisit {
                if today.conditions.contains(.wet) && last.conditions.contains(.dry) {
                    sentence += String(localized: ", förra gången var det torrt")
                } else if today.conditions.contains(.dry) && last.conditions.contains(.wet) {
                    sentence += String(localized: ", förra gången var det blött")
                }
            }
            sentences.append(sentence + ".")
        }

        if let session = today.session, !session.fastestPerTrack.isEmpty {
            let parts = session.fastestPerTrack.map { fastest -> String in
                var part = "\(fastest.track.name) – \(fastest.rider.name) \(TimeFormat.lap(fastest.time))"
                if let record = history.records.first(where: { $0.trackName.normalizedKey == fastest.track.name.normalizedKey }),
                   fastest.time < record.time {
                    part += String(localized: " (nytt banrekord!)")
                }
                return part
            }
            sentences.append(String(localized: "Dagens snabbaste: \(parts.joined(separator: ", "))."))
        } else if !history.records.isEmpty {
            let parts = history.records.prefix(3).map { "\($0.trackName) \(TimeFormat.lap($0.time)) (\($0.riderName))" }
            sentences.append(String(localized: "Banrekord att slå: \(parts.joined(separator: ", "))."))
        } else {
            sentences.append(String(localized: "Dagens tider blir banrekorden att slå nästa gång."))
        }

        if let top = history.regulars.first {
            sentences.append(String(localized: "Flitigast här: \(top.name) med \(top.visits) pass."))
        }
        return sentences.joined(separator: " ")
    }

    // MARK: - Hjälp

    static func ordinal(_ n: Int) -> String {
        let words = [
            String(localized: "Första"), String(localized: "Andra"), String(localized: "Tredje"),
            String(localized: "Fjärde"), String(localized: "Femte"), String(localized: "Sjätte"),
            String(localized: "Sjunde"), String(localized: "Åttonde"), String(localized: "Nionde"),
            String(localized: "Tionde"), String(localized: "Elfte"), String(localized: "Tolfte"),
        ]
        return words.indices.contains(n - 1) ? words[n - 1] : String(localized: "\(n):e", comment: "Ordningstal, t.ex. 13:e")
    }

    static func relative(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ...0: return String(localized: "tidigare idag")
        case 1: return String(localized: "igår")
        case 2..<14: return String(localized: "för \(days) dagar sedan")
        case 14..<60: return String(localized: "för \(days / 7) veckor sedan")
        default: return String(localized: "för \(days / 30) månader sedan")
        }
    }

    private static func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale))
    }

    /// "a, b och c"
    static func list(_ items: [String]) -> String {
        items.formatted(.list(type: .and).locale(AppLanguage.locale))
    }

    /// "blött efter 15 mm nederbörd och lera" / "torrt, sand och hopp"
    private static func surfaceDescription(_ conditions: Set<Condition>, weather: WeatherInfo?) -> String? {
        var head: String?
        if conditions.contains(.wet) {
            let rain = weather.map { $0.precipitationLast24h.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.locale)) }
            head = rain.map { String(localized: "blött efter \($0) mm nederbörd senaste dygnet") } ?? Condition.wet.titleWord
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
