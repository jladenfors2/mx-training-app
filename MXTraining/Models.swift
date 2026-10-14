import Foundation

struct Rider: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    /// MX icon next to the name. Missing in riders saved by older versions – a fallback icon based on the name is used instead.
    var icon: RiderIcon?
}

struct Track: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    /// Description of this particular track. Missing in tracks saved by older versions.
    var notes: String?
    /// Photo of the track (file name in `PhotoStorage`).
    var photoFileName: String?

    var trimmedNotes: String? { notes?.nilIfBlank }
}

/// One run (lap) for a rider on a track. `end == nil` means the clock is running.
struct Run: Identifiable, Codable, Hashable {
    var id = UUID()
    var riderID: UUID
    var trackID: UUID
    var start: Date
    var end: Date?
    /// The rider did not finish the lap (DNF). Missing in laps saved by older versions.
    var dnf: Bool?
    /// Timestamps of the splits during the lap. Missing in laps saved by older versions.
    var splits: [Date]?

    var isRunning: Bool { end == nil }
    var isDNF: Bool { dnf == true }
    var duration: TimeInterval? { end.map { $0.timeIntervalSince(start) } }
    /// The lap time – `nil` for DNF and laps in progress.
    var lapTime: TimeInterval? { isDNF ? nil : duration }

    /// Splits counted from the start (S1, S2 …).
    var splitTimes: [TimeInterval] {
        (splits ?? []).map { $0.timeIntervalSince(start) }
    }

    /// Time per sector: start → S1 → S2 … → finish. Only for completed laps with splits.
    var sectorTimes: [TimeInterval]? {
        guard let lapTime, let splits, !splits.isEmpty else { return nil }
        let points = [0] + splitTimes + [lapTime]
        return zip(points.dropFirst(), points).map { $0 - $1 }
    }
}

/// Best sector times for a rider on a track.
struct SectorStats {
    /// Best time per sector (`nil` if the rider has no complete laps with splits).
    let best: [TimeInterval?]

    /// Ideal lap: the sum of the rider's best sectors.
    var ideal: TimeInterval? {
        guard !best.isEmpty, !best.contains(where: { $0 == nil }) else { return nil }
        return best.compactMap { $0 }.reduce(0, +)
    }
}

struct LapStats {
    /// All finished laps in order. `nil` = DNF.
    let laps: [TimeInterval?]

    var times: [TimeInterval] { laps.compactMap { $0 } }
    /// Completed laps.
    var count: Int { times.count }
    /// Completed laps + DNF.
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
    /// Place, photo and conditions. Missing for sessions saved before that feature.
    var site: SiteInfo?
    /// Free-text description of the track/session.
    var notes: String?
    /// Set while the session is shared live with other phones.
    var live: LiveLink?

    var isFinished: Bool { finishedAt != nil }
    var conditions: [Condition] { site?.conditions ?? [] }
    var trimmedNotes: String? { notes?.nilIfBlank }

    /// Fastest rider per track (tracks without times are left out).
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

    /// Finished laps (completed and DNF) in order.
    func completedRuns(rider: UUID, track: UUID) -> [Run] {
        runs
            .filter { $0.riderID == rider && $0.trackID == track && !$0.isRunning }
            .sorted { $0.start < $1.start }
    }

    /// Number of sectors on the track – based on the most common number of splits (+ 1 to the finish).
    /// `nil` if no completed laps on the track have splits.
    func sectorCount(track: UUID) -> Int? {
        let counts = runs
            .filter { $0.trackID == track && $0.lapTime != nil }
            .compactMap { $0.splits?.count }
            .filter { $0 > 0 }
        let frequency = Dictionary(counts.map { ($0, 1) }, uniquingKeysWith: +)
        // On a tie: more splits wins.
        guard let mostCommon = frequency.max(by: { ($0.value, $0.key) < ($1.value, $1.key) })?.key else { return nil }
        return mostCommon + 1
    }

    /// The rider's best sector times. Laps with a different number of splits are not included.
    func sectorStats(rider: UUID, track: UUID, sectorCount: Int) -> SectorStats {
        let laps = completedRuns(rider: rider, track: track)
            .compactMap(\.sectorTimes)
            .filter { $0.count == sectorCount }
        return SectorStats(best: (0..<sectorCount).map { i in laps.map { $0[i] }.min() })
    }

    /// The splits from the rider's fastest completed lap with splits – for live comparison.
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
    /// Used to match riders and tracks between sessions.
    var normalizedKey: String {
        trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Trimmed text, or `nil` if it is empty.
    var nilIfBlank: String? {
        let text = trimmed
        return text.isEmpty ? nil : text
    }
}
