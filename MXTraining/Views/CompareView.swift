import Charts
import SwiftUI

/// Compares a rider's times on a track across all saved sessions.
struct CompareView: View {
    @Environment(Store.self) private var store
    @State private var riderName = ""
    @State private var trackName = ""

    var body: some View {
        let riderNames = store.knownRiderNames.sorted { $0.localizedCompare($1) == .orderedAscending }
        let trackNames = store.knownTrackNames
        let history = store.history(riderName: riderName, trackName: trackName)

        ThemedList {
            Section {
                Picker(String(localized: "rider.single", defaultValue: "Rider", comment: "A single rider – column header/picker"), selection: $riderName) {
                    ForEach(riderNames, id: \.self) { Text($0).tag($0) }
                }
                Picker("Track", selection: $trackName) {
                    ForEach(trackNames, id: \.self) { Text($0).tag($0) }
                }
            }

            if history.isEmpty {
                Section {
                    Text("\(riderName) has no times on \(trackName) yet.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section("Progress") {
                    ProgressChart(history: history)
                        .frame(height: 220)
                        .padding(.vertical, 8)
                }

                Section("Sessions") {
                    ForEach(Array(history.enumerated().reversed()), id: \.element.id) { index, entry in
                        HistoryRow(entry: entry, previous: index > 0 ? history[index - 1] : nil)
                    }
                }
            }

            Section("Records on \(trackName)") {
                let records = records(for: trackName, riders: riderNames)
                if records.isEmpty {
                    Text("No times yet.").foregroundStyle(.secondary)
                }
                ForEach(Array(records.enumerated()), id: \.element.name) { index, record in
                    HStack {
                        Text("\(index + 1).")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(width: 26, alignment: .leading)
                        RiderBadge(icon: store.knownIcon(for: record.name) ?? .fallback(for: record.name), size: 24)
                        Text(record.name)
                            .fontWeight(record.name.normalizedKey == riderName.normalizedKey ? .semibold : .regular)
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text(TimeFormat.lap(record.time))
                                .monospacedDigit()
                                .fontWeight(.semibold)
                            Text(record.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Compare")
        .onAppear {
            if riderName.isEmpty { riderName = riderNames.first ?? "" }
            if trackName.isEmpty { trackName = trackNames.first ?? "" }
        }
    }

    private struct Record {
        let name: String
        let time: TimeInterval
        let date: Date
    }

    private func records(for trackName: String, riders: [String]) -> [Record] {
        riders.compactMap { name in
            store.history(riderName: name, trackName: trackName)
                .compactMap { entry in entry.stats.best.map { Record(name: name, time: $0, date: entry.session.date) } }
                .min { $0.time < $1.time }
        }
        .sorted { $0.time < $1.time }
    }
}

private struct ProgressChart: View {
    let history: [Store.HistoryEntry]

    var body: some View {
        Chart {
            ForEach(history) { entry in
                if let best = entry.stats.best {
                    LineMark(x: .value("Date", entry.session.date), y: .value("Time", best))
                        .foregroundStyle(by: .value("Series", String(localized: "Best")))
                    PointMark(x: .value("Date", entry.session.date), y: .value("Time", best))
                        .foregroundStyle(by: .value("Series", String(localized: "Best")))
                }
                if let average = entry.stats.average {
                    LineMark(x: .value("Date", entry.session.date), y: .value("Time", average))
                        .foregroundStyle(by: .value("Series", String(localized: "Average")))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 3]))
                }
            }
        }
        .chartForegroundStyleScale([String(localized: "Best"): Color.brand, String(localized: "Average"): Color.gray])
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let seconds = value.as(Double.self) {
                        Text(TimeFormat.lap(seconds))
                    }
                }
            }
        }
    }
}

private struct HistoryRow: View {
    let entry: Store.HistoryEntry
    let previous: Store.HistoryEntry?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.session.title)
                    .font(.headline)
                Text(entry.session.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(entry.stats.count) laps\(entry.stats.dnfCount > 0 ? " · \(entry.stats.dnfCount) DNF" : "") · avg \(TimeFormat.lap(entry.stats.average))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !entry.session.conditions.isEmpty {
                    Text(entry.session.conditions.map(\.label).joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Color.brand)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(TimeFormat.lap(entry.stats.best))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                if let best = entry.stats.best, let previousBest = previous?.stats.best {
                    let delta = best - previousBest
                    Text(TimeFormat.delta(delta))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(delta < 0 ? .green : (delta > 0 ? .red : .secondary))
                }
            }
        }
    }
}
