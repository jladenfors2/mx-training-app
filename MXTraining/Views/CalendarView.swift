import SwiftUI

/// One month at a time with a dot for every finished session. Tap a dot to open the session.
struct CalendarView: View {
    @Environment(Store.self) private var store
    /// Opens a session's results (the description is at the top).
    var onOpen: (UUID) -> Void

    /// First day of the month shown.
    @State private var month = Calendar.current.startOfMonth(for: .now)
    /// Set when the tapped day has more than one session.
    @State private var dayChoice: DayChoice?

    private let calendar = Calendar.current

    var body: some View {
        ThemedList {
            Section {
                VStack(spacing: 12) {
                    header
                    MonthGrid(month: month, sessionsByDay: sessionsByDay, calendar: calendar) { sessions in
                        open(sessions)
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
        }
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

    private func step(_ months: Int) {
        guard let next = calendar.date(byAdding: .month, value: months, to: month) else { return }
        withAnimation { month = next }
    }

    private func open(_ sessions: [TrainingSession]) {
        if sessions.count == 1, let session = sessions.first {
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
}

/// Weekday headings and one cell per day, weeks starting on the user's first weekday.
private struct MonthGrid: View {
    let month: Date
    let sessionsByDay: [Int: [TrainingSession]]
    let calendar: Calendar
    let onSelect: ([TrainingSession]) -> Void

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
    let onSelect: ([TrainingSession]) -> Void

    var body: some View {
        Button {
            onSelect(sessions)
        } label: {
            VStack(spacing: 4) {
                Text("\(day)")
                    .font(.callout.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Color.brand : (sessions.isEmpty ? Color.secondary : Color.primary))
                HStack(spacing: 3) {
                    // At most three dots fit; more sessions show as a plus.
                    ForEach(sessions.prefix(3)) { _ in
                        Circle()
                            .fill(Color.brand)
                            .frame(width: 7, height: 7)
                    }
                    if sessions.count > 3 {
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
        .disabled(sessions.isEmpty)
        .accessibilityLabel(Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.locale))))
        .accessibilityValue(sessions.isEmpty ? Text(verbatim: "") : Text("\(sessions.count) sessions"))
    }
}

extension Calendar {
    /// Midnight on the first day of the date's month.
    func startOfMonth(for date: Date) -> Date {
        self.date(from: dateComponents([.year, .month], from: date)) ?? startOfDay(for: date)
    }
}
