import SwiftUI
import UIKit

struct TimingView: View {
    @Environment(Store.self) private var store
    let sessionID: UUID
    /// Anropas med `true` när träningen avslutats, `false` när vyn bara stängs.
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
    /// Satt när en åkare visas i helskärm (svep för att byta åkare).
    @State private var focusedRiderID: UUID?

    /// Skydd mot att ett dubbeltryck startar och direkt stoppar klockan.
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
            // Skärmbildsläge: -demoTrack <index> -demoFocus <åkare>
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
                        Text(track.trimmedNotes ?? String(localized: "Visa bild"))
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
                            onTap: { tap(rider: rider, track: track, session: session) },
                            onSplit: { if let running { split(running) } },
                            onDNF: { if let running { didNotFinish(running) } },
                            onCancel: { if let running { cancel(running) } },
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
                                onTap: { tap(rider: rider, track: track, session: session) },
                                onSplit: { if let running { split(running) } },
                                onDNF: { if let running { didNotFinish(running) } },
                                onCancel: { if let running { cancel(running) } },
                                onExpand: { withAnimation(.snappy) { focusedRiderID = rider.id } }
                            )
                        }
                    }
                    .padding()
                }
                .transition(.opacity)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                showFinishConfirm = true
            } label: {
                HStack {
                    Image(systemName: "flag.checkered")
                    Text("Avsluta träning")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .padding(.horizontal)
            .padding(.bottom, 4)
        }
        .background { StillBackground(fileName: session.site?.photoFileName) }
        .navigationTitle(session.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Stäng") { onClose(false) }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Ångra", systemImage: "arrow.uturn.backward") { undo() }
                    .disabled(undoStack.isEmpty)
                Button(focusedRiderID == nil ? LocalizedStringKey("En åkare i taget") : LocalizedStringKey("Alla åkare"),
                       systemImage: focusedRiderID == nil ? "rectangle.portrait" : "square.grid.2x2") {
                    withAnimation(.snappy) {
                        // Börja med en åkare som är ute, annars den första.
                        focusedRiderID = focusedRiderID == nil
                            ? (session.runs.first(where: \.isRunning)?.riderID ?? session.riders.first?.id)
                            : nil
                    }
                }
                .disabled(session.riders.isEmpty)
                Menu("Mer", systemImage: "ellipsis.circle") {
                    Button("Visa tider", systemImage: "tablecells") { showResults = true }
                    Button("Lägg till åkare", systemImage: "person.badge.plus") {
                        newName = ""
                        showAddRider = true
                    }
                    Button("Lägg till bana", systemImage: "plus.square.on.square") {
                        newName = ""
                        showAddTrack = true
                    }
                    Button("Bild och beskrivning – \(track.name)", systemImage: "camera") {
                        trackDetail = TrackRef(id: track.id)
                    }
                    Divider()
                    Button("Radera träningen", systemImage: "trash", role: .destructive) {
                        showDiscardConfirm = true
                    }
                }
            }
        }
        .confirmationDialog("Avsluta träningen?", isPresented: $showFinishConfirm, titleVisibility: .visible) {
            Button("Avsluta och visa resultat") {
                store.finish(sessionID)
                // Beskrivningen skrivs i bakgrunden och syns sedan i historiken.
                Task { [store, sessionID] in await store.writeNotes(for: sessionID) }
                onClose(true)
            }
            Button("Fortsätt köra", role: .cancel) {}
        } message: {
            if session.runningCount > 0 {
                Text("\(session.runningCount) åkare har klockan igång. De tiderna sparas inte.")
            } else {
                Text("Träningen sparas, får en beskrivning och kan jämföras med senare träningar.")
            }
        }
        .confirmationDialog("Radera hela träningen?", isPresented: $showDiscardConfirm, titleVisibility: .visible) {
            Button("Radera", role: .destructive) {
                store.delete(sessionID)
                onClose(false)
            }
        } message: {
            Text("Alla tider från den här träningen försvinner.")
        }
        .alert("Ny åkare", isPresented: $showAddRider) {
            TextField("Namn", text: $newName)
            Button("Lägg till") {
                let name = newName.trimmed
                guard !name.isEmpty else { return }
                let used = Set(store.session(sessionID)?.riders.map(\.displayIcon) ?? [])
                let rider = Rider(name: name, icon: store.suggestedIcon(for: name, avoiding: used))
                store.update(sessionID) { $0.riders.append(rider) }
            }
            Button("Avbryt", role: .cancel) {}
        }
        .alert("Ny bana", isPresented: $showAddTrack) {
            TextField("Namn", text: $newName)
            Button("Lägg till") {
                let name = newName.trimmed
                guard !name.isEmpty else { return }
                let track = Track(name: name)
                store.update(sessionID) { $0.tracks.append(track) }
                selectedTrackID = track.id
            }
            Button("Avbryt", role: .cancel) {}
        }
        .sheet(item: $trackDetail) { ref in
            TrackDetailSheet(sessionID: sessionID, trackID: ref.id)
        }
        .sheet(isPresented: $showResults) {
            NavigationStack {
                ResultsView(sessionID: sessionID)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Klar") { showResults = false }
                        }
                    }
            }
        }
    }

    private func trackBar(session: TrainingSession, selected: Track) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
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
                .accessibilityLabel("Lägg till bana")
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
        .background(.bar)
    }

    // MARK: - Tidtagning

    private func tap(rider: Rider, track: Track, session: TrainingSession) {
        let now = Date.now
        if let run = session.runningRun(for: rider.id) {
            guard now.timeIntervalSince(run.start) >= minimumRunTime else { return }
            store.stopRun(run.id, in: sessionID, at: now)
            undoStack.append(.stopped(run.id))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            let id = store.startRun(rider: rider.id, track: track.id, in: sessionID, at: now)
            undoStack.append(.started(id))
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        }
    }

    private func split(_ run: Run) {
        let now = Date.now
        // Skydd mot dubbeltryck: minst en sekund sedan start/förra mellantiden.
        let previous = run.splits?.last ?? run.start
        guard now.timeIntervalSince(previous) >= 1 else { return }
        store.addSplit(run.id, in: sessionID, at: now)
        undoStack.append(.split(run.id))
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    private func didNotFinish(_ run: Run) {
        store.markDNF(run.id, in: sessionID, at: .now)
        undoStack.append(.dnf(run.id))
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func cancel(_ run: Run) {
        store.deleteRun(run.id, in: sessionID)
        undoStack.removeAll { $0.runID == run.id }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func undo() {
        guard let event = undoStack.popLast() else { return }
        store.undo(event, in: sessionID)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

private struct TrackRef: Identifiable {
    let id: UUID
}
