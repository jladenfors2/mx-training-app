import SwiftUI

/// One month at a time with a dot for every finished session. Tap a dot to open the session.
/// If MX Training Planner is connected, its competitions and practices are shown too.
struct CalendarView: View {
    @Environment(Store.self) private var store
    @Environment(PlannerSync.self) private var planner
    /// Opens a session's results (the description is at the top).
    var onOpen: (UUID) -> Void

    /// First day of the month shown.
    @State private var month = Calendar.current.startOfMonth(for: .now)
    /// Set when the tapped day has more than one session.
    @State private var dayChoice: DayChoice?
    /// Set when the tapped day has something from the planner.
    @State private var plannerDay: PlannerDaySelection?
    @State private var plannerError: String?

    private let calendar = Calendar.current

    var body: some View {
        ThemedList {
            Section {
                VStack(spacing: 12) {
                    header
                    MonthGrid(month: month, sessionsByDay: sessionsByDay, plannerByDay: plannerByDay, calendar: calendar) { date in
                        open(date)
                    }
                }
                .padding(.vertical, 6)
                .gesture(
                    DragGesture(minimumDistance: 30)
                        .onEnded { value in
                            guard abs(value.translation.width) > abs(value.translation.height) else { return }
                            step(value.translation.width < 0 ? 1 : -1)
                        }
                )
            }

            if planner.isConnected, let url = planner.websiteURL {
                Section {
                    Link(destination: url) {
                        Label("Open MX Training Planner", systemImage: "arrow.up.right.square")
                    }
                }
            }

            Section {
                if monthSessions.isEmpty {
                    Text("No sessions this month.")
                        .foregroundStyle(.secondary)
                }
                ForEach(monthSessions) { session in
                    Button {
                        onOpen(session.id)
                    } label: {
                        SessionRow(session: session)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !monthPlan.isEmpty {
                Section("MX Training Planner") {
                    PlannerItemRows(items: monthPlan)
                }
            }

            PlannerConnectionSection(error: $plannerError)
        }
        .refreshable { await refreshPlanner(showErrors: true) }
        .task { await refreshPlanner(showErrors: false) }
        .navigationTitle("Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Today") {
                    withAnimation { month = calendar.startOfMonth(for: .now) }
                }
                .disabled(month == calendar.startOfMonth(for: .now))
            }
        }
        .confirmationDialog(
            dayChoice.map { String(localized: "Sessions on \($0.title)") } ?? "",
            isPresented: Binding(get: { dayChoice != nil }, set: { if !$0 { dayChoice = nil } }),
            titleVisibility: .visible,
            presenting: dayChoice
        ) { choice in
            ForEach(choice.sessions) { session in
                Button(session.title) { onOpen(session.id) }
            }
        }
        .sheet(item: $plannerDay) { selection in
            PlannerDaySheet(date: selection.date, items: planItems(on: selection.date), sessions: sessions(on: selection.date)) { id in
                plannerDay = nil
                onOpen(id)
            }
            .presentationDetents([.medium, .large])
        }
        .alert("MX Training Planner", isPresented: Binding(get: { plannerError != nil }, set: { if !$0 { plannerError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(plannerError ?? "")
        }
        .onAppear {
            #if DEBUG
            // Screenshot mode: -demoRoute calendar opens on the month of the latest session.
            if UserDefaults.standard.string(forKey: "demoRoute") == "calendar", let latest = store.finishedSessions.first {
                month = calendar.startOfMonth(for: latest.date)
            }
            #endif
        }
    }

    private var header: some View {
        HStack {
            Button("Previous month", systemImage: "chevron.left") { step(-1) }
                .labelStyle(.iconOnly)
            Spacer()
            Text(monthTitle)
                .font(.title3.bold())
                .contentTransition(.numericText())
            Spacer()
            Button("Next month", systemImage: "chevron.right") { step(1) }
                .labelStyle(.iconOnly)
        }
        .font(.title3)
        .buttonStyle(.borderless)
    }

    private var monthTitle: String {
        let text = month.formatted(.dateTime.month(.wide).year().locale(AppLanguage.locale))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// Finished sessions in the month shown, newest first.
    private var monthSessions: [TrainingSession] {
        store.finishedSessions.filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
    }

    /// Sessions in the month shown per day of the month, oldest first.
    private var sessionsByDay: [Int: [TrainingSession]] {
        Dictionary(grouping: monthSessions.reversed()) { calendar.component(.day, from: $0.date) }
    }

    /// What the planner has in the month shown, in date order.
    private var monthPlan: [PlannerItem] {
        guard let plan = planner.calendar, let days = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let first = PlannerDay(month)
        let last = PlannerDay(calendar.date(byAdding: .day, value: days.count - 1, to: month) ?? month)
        // A practice added from a session here is already shown as the session.
        let sessionKeys = Set(store.finishedSessions.map(\.id.plannerKey))
        let trainedDays = Set(monthSessions.map { PlannerDay($0.date) })
        let today = PlannerDay(.now)
        let competitions = plan.competitions.filter { $0.date <= last && first <= ($0.end ?? $0.date) }.map(PlannerItem.competition)
        let trainings = plan.trainings
            .filter { first <= $0.date && $0.date <= last && !($0.isFromApp && $0.appSession.map(sessionKeys.contains) ?? false) }
            .map { PlannerItem.training($0, $0.state(today: today, trainedDays: trainedDays)) }
        return (competitions + trainings).sorted { $0.date < $1.date }
    }

    /// The planner's competitions and practices per day of the month.
    private var plannerByDay: [Int: [PlannerItem]] {
        let items = monthPlan
        guard !items.isEmpty, let days = calendar.range(of: .day, in: .month, for: month) else { return [:] }
        var result: [Int: [PlannerItem]] = [:]
        for day in days {
            guard let date = calendar.date(byAdding: .day, value: day - 1, to: month) else { continue }
            let found = items.filter { $0.covers(PlannerDay(date)) }
            if !found.isEmpty { result[day] = found }
        }
        return result
    }

    private func planItems(on date: Date) -> [PlannerItem] {
        monthPlan.filter { $0.covers(PlannerDay(date)) }
    }

    private func sessions(on date: Date) -> [TrainingSession] {
        sessionsByDay[calendar.component(.day, from: date)] ?? []
    }

    private func refreshPlanner(showErrors: Bool) async {
        do {
            try await planner.refresh()
        } catch is CancellationError {
        } catch {
            // A lost connection is always worth telling; being offline only when the user asked for an update.
            if showErrors || error as? PlannerError == .notConnected { plannerError = error.localizedDescription }
        }
    }

    private func step(_ months: Int) {
        guard let next = calendar.date(byAdding: .month, value: months, to: month) else { return }
        withAnimation { month = next }
    }

    private func open(_ date: Date) {
        let sessions = sessions(on: date)
        if !planItems(on: date).isEmpty {
            plannerDay = PlannerDaySelection(date: date)
        } else if sessions.count == 1, let session = sessions.first {
            onOpen(session.id)
        } else if let first = sessions.first {
            let title = first.date.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale))
            dayChoice = DayChoice(title: title, sessions: sessions)
        }
    }

    private struct DayChoice {
        let title: String
        let sessions: [TrainingSession]
    }

    private struct PlannerDaySelection: Identifiable {
        let date: Date
        var id: Date { date }
    }
}

/// Weekday headings and one cell per day, weeks starting on the user's first weekday.
private struct MonthGrid: View {
    let month: Date
    let sessionsByDay: [Int: [TrainingSession]]
    let plannerByDay: [Int: [PlannerItem]]
    let calendar: Calendar
    let onSelect: (Date) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(cells) { cell in
                switch cell {
                case .weekday(_, let symbol):
                    Text(symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.sand)
                        .frame(maxWidth: .infinity)
                case .blank:
                    Color.clear.frame(height: 48)
                case .day(let day):
                    DayCell(
                        day: day,
                        date: date(for: day),
                        isToday: calendar.isDateInToday(date(for: day)),
                        sessions: sessionsByDay[day] ?? [],
                        planned: plannerByDay[day] ?? [],
                        onSelect: onSelect
                    )
                }
            }
        }
    }

    /// Weekday headings, empty cells before the 1st and the days – one list so every cell has its own id.
    private enum Cell: Identifiable {
        case weekday(Int, String)
        case blank(Int)
        case day(Int)

        var id: String {
            switch self {
            case .weekday(let index, _): "weekday-\(index)"
            case .blank(let index): "blank-\(index)"
            case .day(let day): "day-\(day)"
            }
        }
    }

    private var cells: [Cell] {
        weekdaySymbols.enumerated().map { Cell.weekday($0.offset, $0.element) }
            + (0..<leadingBlanks).map(Cell.blank)
            + (1...dayCount).map(Cell.day)
    }

    private var dayCount: Int {
        calendar.range(of: .day, in: .month, for: month)?.count ?? 30
    }

    /// Empty cells before the 1st so it lands on the right weekday.
    private var leadingBlanks: Int {
        (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
    }

    /// Very short weekday names (M T W …) starting on the first weekday.
    private var weekdaySymbols: [String] {
        var localized = calendar
        localized.locale = AppLanguage.locale
        let symbols = localized.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    private func date(for day: Int) -> Date {
        calendar.date(byAdding: .day, value: day - 1, to: month) ?? month
    }
}

private struct DayCell: View {
    let day: Int
    let date: Date
    let isToday: Bool
    let sessions: [TrainingSession]
    let planned: [PlannerItem]
    let onSelect: (Date) -> Void

    /// Orange for sessions in the app and yellow for competitions. Planned practices are green, red when
    /// trained and grey when missed. A session on a planned day is shown by the planned practice turning
    /// red, so only sessions beyond the planned ones get a dot of their own.
    private var dots: [Color] {
        let extraSessions = max(0, sessions.count - planned.filter(\.isTraining).count)
        return Array(repeating: Color.brand, count: extraSessions) + planned.map(\.color)
    }

    private var accessibilityValue: Text {
        let parts = (sessions.isEmpty ? [] : [String(localized: "\(sessions.count) sessions")]) + planned.map(\.accessibilityText)
        return Text(verbatim: parts.joined(separator: ", "))
    }

    var body: some View {
        Button {
            onSelect(date)
        } label: {
            VStack(spacing: 4) {
                Text("\(day)")
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Color.brand : (dots.isEmpty ? Color.secondary : Color.primary))
                HStack(spacing: 3) {
                    // At most three dots fit; more show as a plus.
                    ForEach(Array(dots.prefix(3).enumerated()), id: \.offset) { _, color in
                        Circle()
                            .fill(color)
                            .frame(width: 7, height: 7)
                    }
                    if dots.count > 3 {
                        Image(systemName: "plus")
                            .font(.system(size: 7, weight: .heavy))
                            .foregroundStyle(Color.brand)
                    }
                }
                .frame(height: 7)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background {
                if isToday {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color.brand.opacity(0.6), lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(dots.isEmpty)
        .accessibilityLabel(Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.locale))))
        .accessibilityValue(accessibilityValue)
    }
}

extension Calendar {
    /// Midnight on the first day of the date's month.
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
    }
}
