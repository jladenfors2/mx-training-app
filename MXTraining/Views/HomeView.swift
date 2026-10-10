import SwiftUI

enum Route: Hashable {
    case results(UUID)
    case compare
}

struct SessionRef: Identifiable {
    let id: UUID
}

struct HomeView: View {
    @Environment(Store.self) private var store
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
                            Label("Ny träning", systemImage: "stopwatch.fill")
                                .font(.title3.weight(.semibold))
                                .padding(.vertical, 8)
                        }
                    }
                }

                Section("Tidigare träningar") {
                    if store.finishedSessions.isEmpty {
                        Text("Avslutade träningar sparas här så att du kan jämföra dem senare.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.finishedSessions) { session in
                        NavigationLink(value: Route.results(session.id)) {
                            SessionRow(session: session)
                        }
                    }
                    .onDelete { offsets in
                        let sessions = store.finishedSessions
                        for index in offsets {
                            store.delete(sessions[index].id)
                        }
                    }
                }
            }
            .navigationTitle("MX Training")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Hjälp", systemImage: "questionmark.circle") { showWelcome = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: Route.compare) {
                        Label("Jämför", systemImage: "chart.xyaxis.line")
                    }
                    .disabled(store.sessions.isEmpty)
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .results(let id): ResultsView(sessionID: id)
                case .compare: CompareView()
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
            // Skärmbildsläge: -demoRoute results|compare
            switch UserDefaults.standard.string(forKey: "demoRoute") {
            case "results": if let latest = store.finishedSessions.first { path = [.results(latest.id)]; return }
            case "compare": path = [.compare]; return
            default: break
            }
            #endif
            if !hasSeenWelcome {
                showWelcome = true
            } else if let active = store.activeSession {
                // Om appen stängdes mitt i en träning – öppna tidtagningen direkt igen.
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
        .alert("Kunde inte öppna filen", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
        .onOpenURL { url in
            do {
                let session = try SessionSharing.read(url)
                if timing != nil {
                    // Stäng tidtagningen först (klockorna fortsätter gå) och visa sedan importen.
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
                Text("Pågående träning")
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
        var parts = [String(localized: "\(session.riders.count) åkare"), String(localized: "\(session.completedRunCount) varv")]
        if session.runningCount > 0 { parts.append(String(localized: "\(session.runningCount) ute nu")) }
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
            Text("\(session.riders.count) åkare · \(session.tracks.count) banor · \(session.completedRunCount) varv")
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
