import SwiftUI
import UIKit

struct TimingView: View {
    @Environment(Store.self) private var store
    @Environment(LiveSync.self) private var live
    let sessionID: UUID
    /// Called with `true` when the session has been finished, `false` when the view is just closed.
    var onClose: (_ finished: Bool) -> Void

    @State private var selectedTrackID: UUID?
    @State private var undoStack: [TimingEvent] = []
    @State private var showFinishConfirm = false
    @State private var showDiscardConfirm = false
    @State private var showResults = false
    @State private var showAddRider = false
    @State private var showAddTrack = false
    @State private var newName = ""
    @State private var trackDetail: TrackRef?
    /// Set when a rider is shown in full screen (swipe to switch riders).
    @State private var focusedRiderID: UUID?
    /// A running time to clear, after the user has confirmed.
    @State private var runToClear: ClearRef?
    /// All of a rider's laps on a track to clear, after the user has confirmed.
    @State private var lapsToClear: ClearAllRef?
    /// The live link to share, once it has been created.
    @State private var liveLink: URL?
    @State private var liveError: String?
    @State private var creatingLink = false

    /// Guards against a double tap starting and immediately stopping the clock.
    private let minimumRunTime: TimeInterval = 1.5

    var body: some View {
        NavigationStack {
            if let session = store.session(sessionID), let track = currentTrack(in: session) {
                content(session: session, track: track)
            } else {
                Color.clear
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            #if DEBUG
            // Screenshot mode: -demoTrack <index> -demoFocus <rider>
            if let session = store.session(sessionID) {
                let defaults = UserDefaults.standard
                if defaults.object(forKey: "demoTrack") != nil, session.tracks.indices.contains(defaults.integer(forKey: "demoTrack")) {
                    selectedTrackID = session.tracks[defaults.integer(forKey: "demoTrack")].id
                }
                if let name = defaults.string(forKey: "demoFocus") {
                    focusedRiderID = session.riders.first { $0.name == name }?.id
                }
            }
            #endif
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        // While shared live: send and fetch every three seconds.
        .task(id: store.session(sessionID)?.live != nil) {
            while store.session(sessionID)?.live != nil, !Task.isCancelled {
                await live.sync(sessionID, store: store)
                try? await Task.sleep(for: .seconds(3))
            }
        }
        // A helper's copy is finished by the coach – it is saved here too.
        .onChange(of: store.session(sessionID)?.isFinished == true) { _, finished in
            guard finished, store.session(sessionID)?.isCoach == false else { return }
            Task { [store, sessionID] in await store.writeNotes(for: sessionID) }
            onClose(true)
        }
        .sheet(item: Binding(get: { liveLink.map(LinkRef.init) }, set: { liveLink = $0?.url })) { ref in
            ActivityView(items: [String(localized: "Join the session in MX Training and take section times:"), ref.url])
                .presentationDetents([.medium, .large])
        }
        .confirmationDialog(
            runToClear.map { String(localized: "Clear the time for \($0.riderName)?") } ?? "",
            isPresented: Binding(get: { runToClear != nil }, set: { if !$0 { runToClear = nil } }),
            titleVisibility: .visible,
            presenting: runToClear
        ) { ref in
            Button("Clear the time", role: .destructive) { cancel(ref.run) }
            Button("Keep riding", role: .cancel) {}
        } message: { _ in
            Text("The lap in progress is removed. Finished laps are kept.")
        }
        .confirmationDialog(
            lapsToClear.map { String(localized: "Clear all laps for \($0.riderName) on \($0.trackName)?") } ?? "",
            isPresented: Binding(get: { lapsToClear != nil }, set: { if !$0 { lapsToClear = nil } }),
            titleVisibility: .visible,
            presenting: lapsToClear
        ) { ref in
            Button("Clear all laps", role: .destructive) { clearAll(ref.runIDs) }
            Button("Cancel", role: .cancel) {}
        } message: { ref in
            Text("\(ref.runIDs.count) laps are removed. This can't be undone.")
        }
        .overlay {
            if creatingLink {
                ProgressView("Creating the live link…")
                    .padding(24)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            }
        }
        .alert("Couldn't share live", isPresented: Binding(get: { liveError != nil }, set: { if !$0 { liveError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(liveError ?? "")
        }
    }

    private func currentTrack(in session: TrainingSession) -> Track? {
        session.tracks.first { $0.id == selectedTrackID } ?? session.tracks.first
    }

    private func content(session: TrainingSession, track: Track) -> some View {
        VStack(spacing: 0) {
            trackBar(session: session, selected: track)
            if track.trimmedNotes != nil || track.photoFileName != nil {
                Button {
                    trackDetail = TrackRef(id: track.id)
                } label: {
                    HStack(spacing: 10) {
                        if let photo = track.photoFileName {
                            TrackThumbnail(fileName: photo, size: 40)
                        }
                        Text(track.trimmedNotes ?? String(localized: "Show photo"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background(.bar)
            }
            Divider()
            if let focused = focusedRiderID, session.riders.contains(where: { $0.id == focused }) {
                TabView(selection: Binding(get: { focused }, set: { focusedRiderID = $0 })) {
                    ForEach(session.riders) { rider in
                        let running = session.runningRun(for: rider.id)
                        FocusedRiderView(
                            rider: rider,
                            runningRun: running,
                            otherTrackName: running.flatMap { $0.trackID == track.id ? nil : session.track($0.trackID)?.name },
                            stats: session.stats(rider: rider.id, track: track.id),
                            completedRuns: session.completedRuns(rider: rider.id, track: track.id),
                            referenceSplits: session.referenceSplits(rider: rider.id, track: running?.trackID ?? track.id),
                            isCoach: session.isCoach,
                            onTap: { tap(rider: rider, track: track, session: session) },
                            onSplit: { if let running { split(running) } },
                            onLap: { if let running { lap(running) } },
                            onDNF: { if let running { didNotFinish(running) } },
                            onCancel: { if let running { runToClear = ClearRef(run: running, riderName: rider.name) } },
                            onClearAll: { askClearAll(rider: rider, track: track, session: session) },
                            onCollapse: { withAnimation(.snappy) { focusedRiderID = nil } }
                        )
                        .tag(rider.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                .transition(.opacity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 12, alignment: .top)], spacing: 12) {
                        ForEach(session.riders) { rider in
                            let running = session.runningRun(for: rider.id)
                            RiderTimerCard(
                                rider: rider,
                                runningRun: running,
                                otherTrackName: running.flatMap { $0.trackID == track.id ? nil : session.track($0.trackID)?.name },
                                stats: session.stats(rider: rider.id, track: track.id),
                                referenceSplits: session.referenceSplits(rider: rider.id, track: running?.trackID ?? track.id),
                                isCoach: session.isCoach,
                                onTap: { tap(rider: rider, track: track, session: session) },
                                onSplit: { if let running { split(running) } },
                                onLap: { if let running { lap(running) } },
                                onDNF: { if let running { didNotFinish(running) } },
                                onCancel: { if let running { runToClear = ClearRef(run: running, riderName: rider.name) } },
                                onClearAll: { askClearAll(rider: rider, track: track, session: session) },
                                onExpand: { withAnimation(.snappy) { focusedRiderID = rider.id } }
                            )
                        }
                        AddRiderTile { showAddRider = true }
                    }
                    .padding()
                }
                .transition(.opacity)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if session.isCoach {
                Button {
                    showFinishConfirm = true
                } label: {
                    HStack {
                        Image(systemName: "flag.checkered")
                        Text("Finish session")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .padding(.horizontal)
                .padding(.bottom, 4)
            } else {
                Label("Only the coach can finish the session", systemImage: "person.badge.key")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
        }
        .background { StillBackground(fileName: session.site?.photoFileName) }
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Close") { onClose(false) }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if session.isCoach {
                    Button("Undo", systemImage: "arrow.uturn.backward") { undo() }
                        .disabled(undoStack.isEmpty)
                }
                Button(focusedRiderID == nil ? LocalizedStringKey("One rider at a time") : LocalizedStringKey("All riders"),
                       systemImage: focusedRiderID == nil ? "rectangle.portrait" : "square.grid.2x2") {
                    withAnimation(.snappy) {
                        // Start with a rider who is out, otherwise the first one.
                        focusedRiderID = focusedRiderID == nil
                            ? (session.runs.first(where: \.isRunning)?.riderID ?? session.riders.first?.id)
                            : nil
                    }
                }
                .disabled(session.riders.isEmpty)
                Menu("More", systemImage: "ellipsis.circle") {
                    if session.isCoach {
                        Button(session.live == nil ? LocalizedStringKey("Share live") : LocalizedStringKey("Share the live link again"),
                               systemImage: "antenna.radiowaves.left.and.right") { shareLive() }
                    }
                    Button("Show times", systemImage: "tablecells") { showResults = true }
                    Button("Add rider", systemImage: "person.badge.plus") { showAddRider = true }
                    Button("Add track", systemImage: "plus.square.on.square") {
                        newName = ""
                        showAddTrack = true
                    }
                    Button("Photo and description – \(track.name)", systemImage: "camera") {
                        trackDetail = TrackRef(id: track.id)
                    }
                    if session.isCoach {
                        Divider()
                        Button("Delete session", systemImage: "trash", role: .destructive) {
                            showDiscardConfirm = true
                        }
                    }
                }
            }
        }
        .confirmationDialog("Finish the session?", isPresented: $showFinishConfirm, titleVisibility: .visible) {
            Button("Finish and show results") {
                store.finish(sessionID)
                live.publish(.finish, in: sessionID, store: store)
                // The description is written in the background and then shows up in the history.
                Task { [store, sessionID] in await store.writeNotes(for: sessionID) }
                onClose(true)
            }
            Button("Keep riding", role: .cancel) {}
        } message: {
            if session.runningCount > 0 {
                Text("\(session.runningCount) riders have the clock running. Those times won't be saved.")
            } else {
                Text("The session is saved, gets a description and can be compared with later sessions.")
            }
        }
        .confirmationDialog("Delete the whole session?", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                store.delete(sessionID)
                onClose(false)
            }
        } message: {
            Text("All times from this session will be deleted.")
        }
        .sheet(isPresented: $showAddRider) {
            AddRiderSheet(sessionID: sessionID)
        }
        .alert("New track", isPresented: $showAddTrack) {
            TextField("Name", text: $newName)
            Button("Add") {
                let name = newName.trimmed
                guard !name.isEmpty else { return }
                let track = Track(name: name)
                store.update(sessionID) { $0.tracks.append(track) }
                live.publish(.addTrack(track), in: sessionID, store: store)
                selectedTrackID = track.id
            }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $trackDetail) { ref in
            TrackDetailSheet(sessionID: sessionID, trackID: ref.id)
        }
        .sheet(isPresented: $showResults) {
            NavigationStack {
                ResultsView(sessionID: sessionID)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showResults = false }
                        }
                    }
            }
        }
    }

    private func trackBar(session: TrainingSession, selected: Track) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if session.live != nil {
                    Button {
                        if session.isCoach { shareLive() }
                    } label: {
                        LiveBadge(status: live.status[session.id], isCoach: session.isCoach)
                    }
                    .buttonStyle(.plain)
                }
                ForEach(session.tracks) { track in
                    let isSelected = track.id == selected.id
                    let riding = session.runs.filter { $0.isRunning && $0.trackID == track.id }.count
                    Button {
                        selectedTrackID = track.id
                    } label: {
                        HStack(spacing: 6) {
                            Text(track.name)
                            if riding > 0 {
                                Text("\(riding)")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(.red))
                                    .foregroundStyle(.white)
                            }
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(isSelected ? Color.brand : Theme.card))
                        .foregroundStyle(isSelected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    newName = ""
                    showAddTrack = true
                } label: {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(10)
                        .background(Circle().fill(Theme.card))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add track")
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
        .background(.bar)
    }

    // MARK: - Timing

    private func tap(rider: Rider, track: Track, session: TrainingSession) {
        let now = Date.now
        if let run = session.runningRun(for: rider.id) {
            guard now.timeIntervalSince(run.start) >= minimumRunTime else { return }
            store.stopRun(run.id, in: sessionID, at: now)
            live.publish(.stop(runID: run.id), at: now, in: sessionID, store: store)
            undoStack.append(.stopped(run.id))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            // Only the coach starts riders in a shared session.
            guard session.isCoach else { return }
            let id = store.startRun(rider: rider.id, track: track.id, in: sessionID, at: now)
            live.publish(.start(runID: id, riderID: rider.id, trackID: track.id), at: now, in: sessionID, store: store)
            undoStack.append(.started(id))
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        }
    }

    private func split(_ run: Run) {
        let now = Date.now
        // Double-tap guard: at least one second since the start/previous split.
        let previous = run.splits?.last ?? run.start
        guard now.timeIntervalSince(previous) >= 1 else { return }
        store.addSplit(run.id, in: sessionID, at: now)
        live.publish(.split(runID: run.id), at: now, in: sessionID, store: store)
        undoStack.append(.split(run.id))
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    private func lap(_ run: Run) {
        let now = Date.now
        guard now.timeIntervalSince(run.start) >= minimumRunTime,
              let next = store.lap(run.id, in: sessionID, at: now)
        else { return }
        live.publish(.lap(finished: run.id, next: next), at: now, in: sessionID, store: store)
        undoStack.append(.lap(finished: run.id, next: next))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func didNotFinish(_ run: Run) {
        guard store.session(sessionID)?.isCoach == true else { return }
        let now = Date.now
        store.markDNF(run.id, in: sessionID, at: now)
        live.publish(.dnf(runID: run.id), at: now, in: sessionID, store: store)
        undoStack.append(.dnf(run.id))
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func cancel(_ run: Run) {
        guard store.session(sessionID)?.isCoach == true else { return }
        store.deleteRun(run.id, in: sessionID)
        live.publish(.cancel(runID: run.id), in: sessionID, store: store)
        undoStack.removeAll { $0.involves(run.id) }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func shareLive() {
        guard !creatingLink else { return }
        creatingLink = true
        Task {
            do {
                liveLink = try await live.share(sessionID, store: store)
            } catch {
                liveError = error.localizedDescription
            }
            creatingLink = false
        }
    }

    private func askClearAll(rider: Rider, track: Track, session: TrainingSession) {
        let runIDs = session.completedRuns(rider: rider.id, track: track.id).map(\.id)
        guard session.isCoach, !runIDs.isEmpty else { return }
        lapsToClear = ClearAllRef(riderName: rider.name, trackName: track.name, runIDs: runIDs)
    }

    private func clearAll(_ runIDs: [UUID]) {
        guard store.session(sessionID)?.isCoach == true else { return }
        for id in runIDs {
            store.deleteRun(id, in: sessionID)
            live.publish(.cancel(runID: id), in: sessionID, store: store)
        }
        undoStack.removeAll { event in runIDs.contains { event.involves($0) } }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func undo() {
        guard store.session(sessionID)?.isCoach == true, let event = undoStack.popLast() else { return }
        store.undo(event, in: sessionID)
        live.publish(.undo(event), in: sessionID, store: store)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

/// A dashed tile after the rider cards – adds riders while the session is running.
private struct AddRiderTile: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: "person.badge.plus")
                    .font(.title)
                Text("Add rider")
                    .font(.headline)
            }
            .foregroundStyle(Color.brand)
            .frame(maxWidth: .infinity, minHeight: 170)
            .background {
                RoundedRectangle(cornerRadius: 18)
                    .fill(Theme.mud.opacity(0.5))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18)
                            .strokeBorder(Color.brand.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Adds riders to a running session – type a name or pick one from earlier sessions.
struct AddRiderSheet: View {
    @Environment(Store.self) private var store
    @Environment(LiveSync.self) private var live
    @Environment(\.dismiss) private var dismiss
    let sessionID: UUID

    @State private var name = ""
    @FocusState private var isNameFocused: Bool

    var body: some View {
        NavigationStack {
            ThemedList {
                Section {
                    HStack {
                        TextField("Name", text: $name)
                            .focused($isNameFocused)
                            .submitLabel(.done)
                            .onSubmit { add(name) }
                        Button("Add", systemImage: "plus.circle.fill") { add(name) }
                            .labelStyle(.iconOnly)
                            .disabled(name.trimmed.isEmpty)
                    }
                    SuggestionChips(names: suggestions) { add($0) }
                } footer: {
                    Text("New riders get their own MX icon and can start right away.")
                }
                if let riders = store.session(sessionID)?.riders, !riders.isEmpty {
                    Section("Riders (\(riders.count))") {
                        ForEach(riders) { rider in
                            RiderName(rider: rider, badgeSize: 28)
                        }
                    }
                }
            }
            .navigationTitle("Add rider")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            // Without quick picks, go straight to the keyboard.
            .onAppear { isNameFocused = suggestions.isEmpty }
        }
        .presentationDetents([.medium, .large])
    }

    /// Riders from earlier sessions who aren't in this one.
    private var suggestions: [String] {
        let inSession = Set(store.session(sessionID)?.riders.map(\.name.normalizedKey) ?? [])
        return store.knownRiderNames.filter { !inSession.contains($0.normalizedKey) }
    }

    private func add(_ text: String) {
        let newName = text.trimmed
        name = ""
        guard !newName.isEmpty, let session = store.session(sessionID),
              !session.riders.contains(where: { $0.name.normalizedKey == newName.normalizedKey })
        else { return }
        let rider = Rider(name: newName, icon: store.suggestedIcon(for: newName, avoiding: Set(session.riders.map(\.displayIcon))))
        store.update(sessionID) { $0.riders.append(rider) }
        live.publish(.addRider(rider), in: sessionID, store: store)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

/// "LIVE" with a dot: green when synced in the last 15 seconds, yellow while waiting, red offline.
private struct LiveBadge: View {
    let status: LiveSync.Status?
    let isCoach: Bool

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            HStack(spacing: 6) {
                Circle()
                    .fill(color(now: context.date))
                    .frame(width: 8, height: 8)
                Text("LIVE")
                    .font(.caption.weight(.heavy))
                Image(systemName: isCoach ? "square.and.arrow.up" : "person.2.fill")
                    .font(.caption2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Capsule().fill(Theme.card))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isCoach ? Text("Live – share the link again") : Text("Live session"))
    }

    private func color(now: Date) -> Color {
        switch status {
        case .synced(let date) where now.timeIntervalSince(date) < 15: Theme.lime
        case .offline: Theme.race
        default: Theme.sign
        }
    }
}

private struct ClearAllRef: Identifiable {
    let riderName: String
    let trackName: String
    let runIDs: [UUID]
    var id: [UUID] { runIDs }
}

private struct ClearRef: Identifiable {
    let run: Run
    let riderName: String
    var id: UUID { run.id }
}

private struct LinkRef: Identifiable {
    let url: URL
    var id: URL { url }
}

private struct TrackRef: Identifiable {
    let id: UUID
}
