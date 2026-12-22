import Foundation

/// One tap in a session shared live. Every phone builds the same session by applying the
/// events in time order – so several people can tap at once without overwriting each other.
struct LiveEvent: Codable, Hashable, Identifiable {
    enum Kind: Codable, Hashable {
        case start(runID: UUID, riderID: UUID, trackID: UUID)
        case stop(runID: UUID)
        case split(runID: UUID)
        case lap(finished: UUID, next: UUID)
        case dnf(runID: UUID)
        case cancel(runID: UUID)
        case undo(TimingEvent)
        case addRider(Rider)
        case addTrack(Track)
        case finish
    }

    var id = UUID()
    var kind: Kind
    /// When the button was tapped – not when the event arrived.
    var date: Date
    /// The phone that sent it.
    var deviceID: String
}

/// How a session is shared live. Missing for sessions that aren't shared.
struct LiveLink: Codable, Hashable {
    /// The iCloud record zone holding the session's events.
    var zoneName: String
    var ownerName: String
    /// `true` on the coach's phone – the one that started the session and shared it.
    var isOwner: Bool
    var shareURL: URL?
    /// Events already applied to this phone's copy of the session.
    var appliedEventIDs: Set<UUID> = []
    /// Our own events not yet sent (no network).
    var outbox: [LiveEvent] = []
    /// Events received before the run they refer to – applied when it arrives.
    var waiting: [LiveEvent] = []
    /// Where the last fetch ended (an archived `CKServerChangeToken`).
    var changeToken: Data?

    /// Only the coach may start, mark DNF, undo, cancel a time, finish and delete.
    var isCoach: Bool { isOwner }
}

extension TrainingSession {
    /// Whether this phone may start riders, mark DNF, undo and finish – always true when not shared.
    var isCoach: Bool { live?.isCoach ?? true }

    /// The session as it is sent to others: no photos, no GPS position and no sharing state.
    var liveSnapshot: TrainingSession {
        var copy = self
        copy.live = nil
        copy.site?.photoFileName = nil
        copy.site?.latitude = nil
        copy.site?.longitude = nil
        for i in copy.tracks.indices { copy.tracks[i].photoFileName = nil }
        return copy
    }
}

extension Store {
    /// Applies an event from another phone. Returns `false` if it refers to a run that hasn't
    /// arrived yet, so it can be tried again later. Applying the same event twice changes nothing.
    @discardableResult
    func apply(_ event: LiveEvent, to sessionID: UUID) -> Bool {
        guard let session = session(sessionID) else { return false }
        // Counts as applied, so that it isn't tried again.
        guard Received.isPlausible(event.date) else { return true }
        func hasRun(_ id: UUID) -> Bool { session.runs.contains { $0.id == id } }

        switch event.kind {
        case .start(let runID, let riderID, let trackID):
            guard !hasRun(runID) else { return true }
            update(sessionID) { $0.runs.append(Run(id: runID, riderID: riderID, trackID: trackID, start: event.date)) }
        case .stop(let runID):
            guard hasRun(runID) else { return false }
            update(sessionID) { $0.endRun(runID, at: event.date, dnf: false) }
        case .dnf(let runID):
            guard hasRun(runID) else { return false }
            update(sessionID) { $0.endRun(runID, at: event.date, dnf: true) }
        case .split(let runID):
            guard hasRun(runID) else { return false }
            update(sessionID) { session in
                guard let i = session.runs.firstIndex(where: { $0.id == runID }),
                      event.date > session.runs[i].start,
                      session.runs[i].end.map({ event.date < $0 }) ?? true,
                      !(session.runs[i].splits ?? []).contains(event.date)
                else { return }
                session.runs[i].splits = ((session.runs[i].splits ?? []) + [event.date]).sorted()
            }
        case .lap(let finished, let next):
            guard let run = session.runs.first(where: { $0.id == finished }) else { return false }
            update(sessionID) { session in
                session.endRun(finished, at: event.date, dnf: false)
                if !session.runs.contains(where: { $0.id == next }) {
                    session.runs.append(Run(id: next, riderID: run.riderID, trackID: run.trackID, start: event.date))
                }
            }
        case .cancel(let runID):
            update(sessionID) { $0.runs.removeAll { $0.id == runID } }
        case .undo(let timingEvent):
            undo(timingEvent, in: sessionID)
        case .addRider(let rider):
            guard !session.riders.contains(where: { $0.id == rider.id }) else { return true }
            update(sessionID) { $0.riders.append(rider) }
        case .addTrack(let track):
            guard !session.tracks.contains(where: { $0.id == track.id }) else { return true }
            update(sessionID) { $0.tracks.append(Received.track(track)) }
        case .finish:
            guard !session.isFinished else { return true }
            update(sessionID) { session in
                session.runs.removeAll(where: \.isRunning)
                session.finishedAt = event.date
            }
        }
        return true
    }

    /// Applies new events in time order, keeps the ones that have to wait and remembers what was applied.
    func applyLive(_ events: [LiveEvent], to sessionID: UUID) {
        guard let link = session(sessionID)?.live else { return }
        var applied = link.appliedEventIDs
        var waiting: [LiveEvent] = []
        let pending = (link.waiting + events)
            .filter { !applied.contains($0.id) }
            .reduce(into: [UUID: LiveEvent]()) { $0[$1.id] = $1 }
            .values
            .sorted { $0.date < $1.date }
        for event in pending {
            if apply(event, to: sessionID) {
                applied.insert(event.id)
            } else {
                waiting.append(event)
            }
        }
        update(sessionID) {
            $0.live?.appliedEventIDs = applied
            $0.live?.waiting = waiting
        }
    }
}

extension TrainingSession {
    /// Ends a run – the earliest stop wins when two phones stop the same lap.
    mutating func endRun(_ runID: UUID, at date: Date, dnf: Bool) {
        guard let i = runs.firstIndex(where: { $0.id == runID }) else { return }
        if let end = runs[i].end, end <= date { return }
        runs[i].end = date
        runs[i].dnf = dnf ? true : nil
    }
}
