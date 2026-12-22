import CloudKit
import SwiftUI

enum Route: Hashable {
    case results(UUID)
    case compare
    case calendar
}

struct SessionRef: Identifiable {
    let id: UUID
}

private struct InviteRef {
    let metadata: CKShare.Metadata
    let activeTitle: String
}

struct HomeView: View {
    @Environment(Store.self) private var store
    @Environment(LiveSync.self) private var live
    @Environment(PlannerSync.self) private var planner
    @State private var path: [Route] = []
    @State private var showSetup = false
    @State private var pendingStart: UUID?
    @State private var timing: SessionRef?
    @State private var showResultsAfterTiming: UUID?
    @State private var didAutoOpen = false
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var showWelcome = false
    @State private var importing: TrainingSession?
    @State private var pendingImport: TrainingSession?
    @State private var importError: String?
    /// A live session to join once the user has agreed to finish their own session.
    @State private var inviteToConfirm: InviteRef?
    @State private var joining = false

    var body: some View {
        NavigationStack(path: $path) {
            ThemedList {
                if let active = store.activeSession {
                    Section {
                        Button {
                            timing = SessionRef(id: active.id)
                        } label: {
                            ActiveSessionRow(session: active)
                        }
                    }
                } else {
                    Section {
                        Button {
                            showSetup = true
                        } label: {
                            Label("New session", systemImage: "stopwatch.fill")
                                .font(.title3.weight(.semibold))
                                .padding(.vertical, 8)
                        }
                    }
                }

                Section("Latest sessions") {
                    if store.finishedSessions.isEmpty {
                        Text("Finished sessions are saved here so you can compare them later.")
                            .foregroundStyle(.secondary)
                    }
                    // The three latest – the rest are in the calendar.
                    ForEach(latestSessions) { session in
                        NavigationLink(value: Route.results(session.id)) {
                            SessionRow(session: session)
                        }
                    }
                    .onDelete { offsets in
                        let sessions = latestSessions
                        for index in offsets {
                            store.delete(sessions[index].id)
                        }
                    }
                    if store.finishedSessions.count > latestSessions.count {
                        NavigationLink(value: Route.calendar) {
                            Label("All sessions in the calendar (\(store.finishedSessions.count))", systemImage: "calendar")
                                .foregroundStyle(Color.brand)
                        }
                    }
                }
            }
            .navigationTitle("MX Training")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Help", systemImage: "questionmark.circle") { showWelcome = true }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink(value: Route.calendar) {
                        Label("Calendar", systemImage: "calendar")
                    }
                    // Without sessions it can still show, or connect, MX Training Planner.
                    .disabled(store.finishedSessions.isEmpty && !planner.isAvailable)
                    NavigationLink(value: Route.compare) {
                        Label("Compare", systemImage: "chart.xyaxis.line")
                    }
                    .disabled(store.sessions.isEmpty)
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .results(let id): ResultsView(sessionID: id)
                case .compare: CompareView()
                case .calendar: CalendarView { path.append(.results($0)) }
                }
            }
        }
        .sheet(isPresented: $showSetup, onDismiss: {
            if let id = pendingStart {
                pendingStart = nil
                timing = SessionRef(id: id)
            }
        }) {
            SetupView { id in
                pendingStart = id
                showSetup = false
            }
        }
        .fullScreenCover(item: $timing, onDismiss: {
            if let session = pendingImport {
                pendingImport = nil
                importing = session
            }
            if let id = showResultsAfterTiming {
                showResultsAfterTiming = nil
                path.append(.results(id))
            }
        }) { ref in
            TimingView(sessionID: ref.id) { finished in
                if finished { showResultsAfterTiming = ref.id }
                timing = nil
            }
        }
        .onAppear {
            guard !didAutoOpen else { return }
            didAutoOpen = true
            #if DEBUG
            // Screenshot mode: -demoRoute results|compare|calendar
            switch UserDefaults.standard.string(forKey: "demoRoute") {
            case "results": if let latest = store.finishedSessions.first { path = [.results(latest.id)]; return }
            case "compare": path = [.compare]; return
            case "calendar": path = [.calendar]; return
            default: break
            }
            // Test mode: -liveJoinURL <iCloud share link> joins without going through Messages.
            if let link = UserDefaults.standard.string(forKey: "liveJoinURL"), let url = URL(string: link) {
                joining = true
                Task {
                    do {
                        let id = try await live.join(url: url, store: store)
                        timing = SessionRef(id: id)
                    } catch {
                        importError = error.localizedDescription
                    }
                    joining = false
                }
                return
            }
            #endif
            if !hasSeenWelcome {
                showWelcome = true
            } else if let active = store.activeSession {
                // If the app was closed in the middle of a session – reopen timing right away.
                timing = SessionRef(id: active.id)
            }
        }
        .sheet(isPresented: $showWelcome, onDismiss: { hasSeenWelcome = true }) {
            WelcomeView()
        }
        .sheet(item: $importing) { session in
            ImportView(session: session) { id in
                path = [.results(id)]
            }
        }
        .alert("Couldn't open the file", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
        .onChange(of: live.pendingInvite) { _, metadata in
            guard let metadata else { return }
            live.pendingInvite = nil
            if let active = store.activeSession, active.live == nil {
                inviteToConfirm = InviteRef(metadata: metadata, activeTitle: active.title)
            } else {
                join(metadata)
            }
        }
        .confirmationDialog(
            "Join the live session?",
            isPresented: Binding(get: { inviteToConfirm != nil }, set: { if !$0 { inviteToConfirm = nil } }),
            titleVisibility: .visible,
            presenting: inviteToConfirm
        ) { invite in
            Button("Finish my session and join") {
                if let active = store.activeSession { store.finish(active.id) }
                join(invite.metadata)
            }
            Button("Cancel", role: .cancel) {}
        } message: { invite in
            Text("\(invite.activeTitle) is in progress. It is finished and saved before you join.")
        }
        .overlay {
            if joining {
                ProgressView("Joining the live session…")
                    .padding(24)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
            }
        }
        .onOpenURL { url in
            do {
                let session = try SessionSharing.read(url)
                if timing != nil {
                    // Close timing first (the clocks keep running) and then show the import.
                    pendingImport = session
                    timing = nil
                } else {
                    showWelcome = false
                    importing = session
                }
            } catch {
                importError = error.localizedDescription
            }
        }
    }
}

private extension HomeView {
    func join(_ metadata: CKShare.Metadata) {
        joining = true
        Task {
            do {
                let id = try await live.join(metadata, store: store)
                showSetup = false
                timing = SessionRef(id: id)
            } catch {
                importError = error.localizedDescription
            }
            joining = false
        }
    }

    /// The three latest finished sessions.
    var latestSessions: [TrainingSession] { Array(store.finishedSessions.prefix(3)) }
}

private struct ActiveSessionRow: View {
    let session: TrainingSession

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "timer")
                .font(.title)
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(Circle().fill(Color.brand))
            VStack(alignment: .leading, spacing: 2) {
                Text("Session in progress")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.brand)
                Text(session.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.sand)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 6)
    }

    private var subtitle: String {
        var parts = [String(localized: "\(session.riders.count) riders"), String(localized: "\(session.completedRunCount) laps")]
        if session.runningCount > 0 { parts.append(String(localized: "\(session.runningCount) out now")) }
        return parts.joined(separator: " · ")
    }
}

struct SessionRow: View {
    let session: TrainingSession

    var body: some View {
        HStack(spacing: 12) {
            if let photo = session.site?.photoFileName {
                SessionPhoto(fileName: photo, thumbnailSize: 60)
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            details
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.title)
                .font(.headline)
            Text(session.date.formatted(date: .complete, time: .shortened))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("\(session.riders.count) riders · \(session.tracks.count) tracks · \(session.completedRunCount) laps")
                .font(.caption)
                .foregroundStyle(.secondary)
            if !session.conditions.isEmpty {
                Text(session.conditions.map(\.label).joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Color.brand)
            }
        }
        .padding(.vertical, 2)
    }
}
