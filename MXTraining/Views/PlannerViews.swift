import AuthenticationServices
import SwiftUI

/// Words for the planner's Swedish keys. The user's own training types are shown as they are.
enum PlannerText {
    static func competition(_ type: String) -> String {
        switch type {
        case "SM": String(localized: "Championship (SM)")
        case "Lokal": String(localized: "Local competition")
        case "Klassiker": String(localized: "Classic race")
        case "Annan": String(localized: "Other competition")
        case "Lager": String(localized: "Training camp")
        default: type
        }
    }

    static func status(_ status: String) -> String {
        switch status {
        case "Planerad": String(localized: "Planned")
        case "Anmäld": String(localized: "Registered")
        case "Genomförd": String(localized: "Completed")
        default: status
        }
    }

    static func hours(_ hours: Double) -> String {
        String(localized: "\(hours.formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.locale))) h", comment: "Number of hours")
    }

    static func dates(_ competition: PlannerCalendar.Competition) -> String {
        let style = Date.FormatStyle.dateTime.day().month(.wide).locale(AppLanguage.locale)
        guard let end = competition.end else { return competition.date.date.formatted(style) }
        return "\(competition.date.date.formatted(style)) – \(end.date.formatted(style))"
    }
}

/// Something in the planner's calendar.
enum PlannerItem: Identifiable {
    case competition(PlannerCalendar.Competition)
    case training(PlannerCalendar.Training, PlannerCalendar.Training.State)

    var id: String {
        switch self {
        case .competition(let competition): "competition-\(competition.id)"
        case .training(let training, _): "training-\(training.id)"
        }
    }

    var date: PlannerDay {
        switch self {
        case .competition(let competition): competition.date
        case .training(let training, _): training.date
        }
    }

    var color: Color {
        switch self {
        case .competition: Theme.sign
        case .training(_, let state): state.color
        }
    }

    var isTraining: Bool {
        if case .training = self { true } else { false }
    }

    /// Read out in the calendar, where the colour alone tells the state.
    var accessibilityText: String {
        switch self {
        case .competition(let competition): competition.name
        case .training(let training, let state): "\(training.type), \(state.label(done: training.done))"
        }
    }

    func covers(_ day: PlannerDay) -> Bool {
        switch self {
        case .competition(let competition): competition.covers(day)
        case .training(let training, _): training.date == day
        }
    }
}

extension PlannerCalendar.Training.State {
    var color: Color {
        switch self {
        case .planned: Theme.lime
        case .trained: Theme.race
        case .missed: .gray
        }
    }

    var symbol: String {
        switch self {
        case .planned: "circle"
        case .trained: "checkmark.circle.fill"
        case .missed: "xmark.circle"
        }
    }

    /// - Parameter done: ticked off in the planner.
    func label(done: Bool) -> String {
        switch self {
        case .planned: String(localized: "Planned")
        case .trained: done ? String(localized: "Completed") : String(localized: "Trained, not ticked off in the planner")
        case .missed: String(localized: "Missed")
        }
    }
}

struct PlannerItemRows: View {
    let items: [PlannerItem]

    var body: some View {
        ForEach(items) { item in
            switch item {
            case .competition(let competition): PlannerCompetitionRow(competition: competition)
            case .training(let training, let state): PlannerTrainingRow(training: training, state: state)
            }
        }
    }
}

/// Everything on one day: the planner's competitions and practices, and the sessions in the app.
struct PlannerDaySheet: View {
    @Environment(\.dismiss) private var dismiss
    let date: Date
    let items: [PlannerItem]
    let sessions: [TrainingSession]
    var onOpen: (UUID) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("MX Training Planner") {
                    PlannerItemRows(items: items)
                }
                if !sessions.isEmpty {
                    Section("Sessions in the app") {
                        ForEach(sessions) { session in
                            Button {
                                onOpen(session.id)
                            } label: {
                                SessionRow(session: session)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle(Text(verbatim: date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.locale))))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct PlannerCompetitionRow: View {
    let competition: PlannerCalendar.Competition

    var body: some View {
        PlannerRow(symbol: "trophy.fill", color: Theme.sign, title: competition.name, date: PlannerText.dates(competition), details: details)
    }

    private var details: String {
        [PlannerText.competition(competition.type), competition.place, PlannerText.status(competition.status)]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}

private struct PlannerTrainingRow: View {
    let training: PlannerCalendar.Training
    let state: PlannerCalendar.Training.State

    var body: some View {
        PlannerRow(
            symbol: state.symbol,
            color: state.color,
            title: training.type,
            date: training.date.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.locale)),
            details: [training.hours > 0 ? PlannerText.hours(training.hours) : nil, state.label(done: training.done)]
                .compactMap { $0 }
                .joined(separator: " · ")
        )
    }
}

private struct PlannerRow: View {
    let symbol: String
    let color: Color
    let title: String
    let date: String
    let details: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(date)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Connects MX Training Planner, or shows which account is connected.
struct PlannerConnectionSection: View {
    @Environment(PlannerSync.self) private var planner
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Binding var error: String?

    @State private var isConnecting = false
    @State private var confirmDisconnect = false
    @State private var confirmDelete = false
    @State private var isDeleting = false

    var body: some View {
        if planner.isConnected {
            Section {
                VStack(alignment: .leading, spacing: 3) {
                    Label("Connected to MX Training Planner", systemImage: "link")
                        .font(.subheadline.weight(.semibold))
                    if let account = planner.calendar?.account.nilIfBlank {
                        Text(account)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let updated = planner.updatedAt {
                        Text("Updated \(updated.formatted(.dateTime.day().month().hour().minute().locale(AppLanguage.locale)))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Button("Disconnect", role: .destructive) { confirmDisconnect = true }
                    .confirmationDialog("Disconnect MX Training Planner?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
                        Button("Disconnect", role: .destructive) { planner.disconnect() }
                    } message: {
                        Text("Its competitions and practices disappear from this calendar. Nothing is deleted in MX Training Planner.")
                    }
                    .disabled(isDeleting)
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    HStack {
                        Text("Delete planner account")
                        if isDeleting {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isDeleting)
                .confirmationDialog("Delete your MX Training Planner account?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete account", role: .destructive, action: deleteAccount)
                } message: {
                    Text("The account and everything saved in MX Training Planner are deleted. This can't be undone. Your sessions in this app stay.")
                }
            }
        } else if planner.isAvailable {
            Section {
                Button(action: connect) {
                    HStack {
                        Label("Connect MX Training Planner", systemImage: "link")
                        if isConnecting {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isConnecting)
            } footer: {
                Text("Optional. Shows your competitions and planned practices here, and lets you add finished sessions to your planner. You log in or create an account on the planner's own page.")
            }
        }
    }

    private func deleteAccount() {
        isDeleting = true
        Task {
            defer { isDeleting = false }
            do {
                try await planner.deleteAccount()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func connect() {
        guard let request = planner.connectRequest() else { return }
        isConnecting = true
        Task {
            defer { isConnecting = false }
            do {
                let callback = try await webAuthenticationSession.authenticate(using: request.url, callbackURLScheme: PlannerSync.callbackScheme)
                try await planner.finishConnecting(request, callback: callback)
            } catch let failure as ASWebAuthenticationSessionError where failure.code == .canceledLogin {
                // The user closed the page.
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// On the results of a finished session: add it to the planner. Hidden unless the planner is connected.
struct AddToPlannerCard: View {
    @Environment(PlannerSync.self) private var planner
    let session: TrainingSession
    @State private var showSheet = false

    var body: some View {
        if planner.isConnected, session.isFinished {
            Group {
                if planner.isAdded(session.id) {
                    Label("Added to MX Training Planner", systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.lime)
                } else {
                    Button {
                        showSheet = true
                    } label: {
                        Label("Add to MX Training Planner", systemImage: "calendar.badge.plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                }
            }
            .sheet(isPresented: $showSheet) {
                AddToPlannerSheet(session: session)
            }
        }
    }
}

private struct AddToPlannerSheet: View {
    @Environment(PlannerSync.self) private var planner
    @Environment(\.dismiss) private var dismiss
    let session: TrainingSession

    @State private var type = ""
    @State private var hours = 1.0
    @State private var note = ""
    /// The planned practice to tick off, or `nil` to add a new one.
    @State private var completes: String?
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if !planned.isEmpty {
                    Section {
                        Picker("Save as", selection: $completes) {
                            ForEach(planned) { training in
                                Text("\(training.type), \(PlannerText.hours(training.hours))").tag(Optional(training.id))
                            }
                            Text("New practice").tag(String?.none)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text("Tick off a planned practice?")
                    } footer: {
                        Text("You have planned this for the same day. Tick it off so the hours aren't counted twice.")
                    }
                }
                Section {
                    LabeledContent("Date", value: session.date.formatted(.dateTime.day().month(.wide).year().locale(AppLanguage.locale)))
                    Picker("Type", selection: $type) {
                        ForEach(types, id: \.self) { Text($0) }
                    }
                    Stepper(value: $hours, in: PlannerSuggestion.hoursRange, step: PlannerSuggestion.hoursStep) {
                        LabeledContent("Length", value: PlannerText.hours(hours))
                    }
                    TextField("Note", text: $note, axis: .vertical)
                } footer: {
                    Text("Only this is sent. Riders and lap times stay in the app.")
                }
            }
            .navigationTitle("Add to planner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Add", action: save)
                            .disabled(type.isEmpty)
                    }
                }
            }
            .alert("Couldn't add the session", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        }
        .interactiveDismissDisabled(isSaving)
        .onAppear {
            hours = PlannerSuggestion.hours(for: session)
            note = PlannerSuggestion.note(for: session)
            completes = planned.first?.id
            type = planned.first?.type ?? PlannerSuggestion.type(from: types)
        }
        .onChange(of: completes) { _, id in
            if let training = planned.first(where: { $0.id == id }) { type = training.type }
        }
    }

    private var day: PlannerDay { PlannerDay(session.date) }

    /// Practices planned for the same day that aren't ticked off yet.
    private var planned: [PlannerCalendar.Training] {
        planner.calendar?.trainings.filter { $0.date == day && !$0.done } ?? []
    }

    /// The user's training types, and any other type a planned practice has.
    private var types: [String] {
        let own = planner.calendar?.trainingTypes ?? []
        return own + Set(planned.map(\.type)).subtracting(own).sorted()
    }

    private func save() {
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await planner.add(PlannerEntry(session: session.id.plannerKey, date: day, type: type, hours: hours, note: note.trimmed, completes: completes))
                dismiss()
            } catch PlannerError.practiceGone {
                // Fetch the changes so that the choices are right for the next try.
                try? await planner.refresh()
                if !planned.contains(where: { $0.id == completes }) { completes = planned.first?.id }
                self.error = PlannerError.practiceGone.localizedDescription
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// What the form is filled in with.
enum PlannerSuggestion {
    static let hoursStep = 0.25
    static let hoursRange = 0.25...24.0

    /// From the start to the last lap, in quarters. The session may have been left open long after the riding.
    static func hours(for session: TrainingSession) -> Double {
        let end = session.runs.compactMap(\.end).max() ?? session.finishedAt ?? session.date
        let hours = end.timeIntervalSince(session.date) / 3600
        let rounded = (hours / hoursStep).rounded() * hoursStep
        return min(max(rounded, hoursRange.lowerBound), hoursRange.upperBound)
    }

    static func note(for session: TrainingSession) -> String {
        var parts = [session.title]
        if let place = session.site?.placeName?.nilIfBlank, !session.title.localizedCaseInsensitiveContains(place) { parts.append(place) }
        return parts.joined(separator: ", ")
    }

    /// Riding on a track if the user has that type.
    static func type(from types: [String]) -> String {
        types.first { $0 == "Bana/MX" } ?? types.first ?? ""
    }
}
