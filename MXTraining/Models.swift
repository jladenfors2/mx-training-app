import Foundation

struct Rider: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    /// MX-ikon vid namnet. Saknas i äldre sparade åkare – då används en reservikon utifrån namnet.
    var icon: RiderIcon?
}

struct Track: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    /// Beskrivning av just den här banan. Saknas i äldre sparade banor.
    var notes: String?
    /// Bild på banan (filnamn i `PhotoStorage`).
    var photoFileName: String?

    var trimmedNotes: String? { notes?.nilIfBlank }
}

/// Ett åk (varv) för en åkare på en bana. `end == nil` betyder att klockan går.
struct Run: Identifiable, Codable, Hashable {
    var id = UUID()
    var riderID: UUID
    var trackID: UUID
    var start: Date
    var end: Date?
    /// Åkaren bröt varvet (Did Not Finish). Saknas i äldre sparade varv.
    var dnf: Bool?
    /// Tidpunkter för mellantider under varvet. Saknas i äldre sparade varv.
    var splits: [Date]?

    var isRunning: Bool { end == nil }
    var isDNF: Bool { dnf == true }
    var duration: TimeInterval? { end.map { $0.timeIntervalSince(start) } }
    /// Varvtiden – `nil` för DNF och pågående varv.
    var lapTime: TimeInterval? { isDNF ? nil : duration }

    /// Mellantider räknat från start (M1, M2 …).
    var splitTimes: [TimeInterval] {
        (splits ?? []).map { $0.timeIntervalSince(start) }
    }

    /// Tid per sektor: start → M1 → M2 … → mål. Bara för fullföljda varv med mellantider.
    var sectorTimes: [TimeInterval]? {
        guard let lapTime, let splits, !splits.isEmpty else { return nil }
        let points = [0] + splitTimes + [lapTime]
        return zip(points.dropFirst(), points).map { $0 - $1 }
    }
}

/// Bästa sektortider för en åkare på en bana.
struct SectorStats {
    /// Bästa tid per sektor (`nil` om åkaren saknar fullständiga varv med mellantider).
    let best: [TimeInterval?]

    /// Idealvarv: summan av åkarens bästa sektorer.
    var ideal: TimeInterval? {
        guard !best.isEmpty, !best.contains(where: { $0 == nil }) else { return nil }
        return best.compactMap { $0 }.reduce(0, +)
    }
}

struct LapStats {
    /// Alla avslutade varv i ordning. `nil` = DNF.
    let laps: [TimeInterval?]

    var times: [TimeInterval] { laps.compactMap { $0 } }
    /// Fullföljda varv.
    var count: Int { times.count }
    /// Fullföljda varv + DNF.
    var attempts: Int { laps.count }
    var dnfCount: Int { attempts - count }
    var best: TimeInterval? { times.min() }
    var lastWasDNF: Bool { laps.last == .some(nil) }
    var last: TimeInterval? { laps.last ?? nil }
    var average: TimeInterval? {
        times.isEmpty ? nil : times.reduce(0, +) / Double(times.count)
    }
}

struct TrainingSession: Identifiable, Codable {
    var id = UUID()
    var title: String
    var date: Date
    var riders: [Rider]
    var tracks: [Track]
    var runs: [Run] = []
    var finishedAt: Date?
    /// Plats, bild och förhållanden. Saknas för träningar sparade före den funktionen.
    var site: SiteInfo?
    /// Fri beskrivning av banan/träningen.
    var notes: String?

    var isFinished: Bool { finishedAt != nil }
    var conditions: [Condition] { site?.conditions ?? [] }
    var trimmedNotes: String? { notes?.nilIfBlank }

    /// Snabbaste åkare per bana (banor utan tider utelämnas).
    var fastestPerTrack: [(track: Track, rider: Rider, time: TimeInterval)] {
        tracks.compactMap { track in
            riders
                .compactMap { rider in stats(rider: rider.id, track: track.id).best.map { (track, rider, $0) } }
                .min { $0.2 < $1.2 }
        }
    }

    var completedRunCount: Int { runs.filter { !$0.isRunning }.count }
    var runningCount: Int { runs.filter(\.isRunning).count }

    func track(_ id: UUID) -> Track? { tracks.first { $0.id == id } }

    func runningRun(for riderID: UUID) -> Run? {
        runs.first { $0.riderID == riderID && $0.isRunning }
    }

    /// Avslutade varv (fullföljda och DNF) i ordning.
    func completedRuns(rider: UUID, track: UUID) -> [Run] {
        runs
            .filter { $0.riderID == rider && $0.trackID == track && !$0.isRunning }
            .sorted { $0.start < $1.start }
    }

    /// Antal sektorer på banan – utgår från det vanligaste antalet mellantider (+ 1 till mål).
    /// `nil` om inga fullföljda varv på banan har mellantider.
    func sectorCount(track: UUID) -> Int? {
        let counts = runs
            .filter { $0.trackID == track && $0.lapTime != nil }
            .compactMap { $0.splits?.count }
            .filter { $0 > 0 }
        let frequency = Dictionary(counts.map { ($0, 1) }, uniquingKeysWith: +)
        // Vid lika många: fler mellantider vinner.
        guard let mostCommon = frequency.max(by: { ($0.value, $0.key) < ($1.value, $1.key) })?.key else { return nil }
        return mostCommon + 1
    }

    /// Bästa sektortider för åkaren. Varv med ett annat antal mellantider räknas inte med.
    func sectorStats(rider: UUID, track: UUID, sectorCount: Int) -> SectorStats {
        let laps = completedRuns(rider: rider, track: track)
            .compactMap(\.sectorTimes)
            .filter { $0.count == sectorCount }
        return SectorStats(best: (0..<sectorCount).map { i in laps.map { $0[i] }.min() })
    }

    /// Mellantiderna från åkarens snabbaste fullföljda varv med mellantider – att jämföra med live.
    func referenceSplits(rider: UUID, track: UUID) -> [TimeInterval]? {
        completedRuns(rider: rider, track: track)
            .filter { $0.lapTime != nil && !($0.splits ?? []).isEmpty }
            .min { ($0.lapTime ?? .infinity) < ($1.lapTime ?? .infinity) }?
            .splitTimes
    }

    func stats(rider: UUID, track: UUID) -> LapStats {
        LapStats(laps: completedRuns(rider: rider, track: track).map(\.lapTime))
    }
}

extension String {
    /// Används för att matcha åkare och banor mellan träningar.
    var normalizedKey: String {
        trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Trimmad text, eller `nil` om den är tom.
    var nilIfBlank: String? {
        let text = trimmed
        return text.isEmpty ? nil : text
    }
}
