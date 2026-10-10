import Charts
import SwiftUI

/// Jämför en åkares tider på en bana över alla sparade träningar.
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
                Picker(String(localized: "rider.single", defaultValue: "Åkare", comment: "En åkare – kolumnrubrik/väljare"), selection: $riderName) {
                    ForEach(riderNames, id: \.self) { Text($0).tag($0) }
                }
                Picker("Bana", selection: $trackName) {
                    ForEach(trackNames, id: \.self) { Text($0).tag($0) }
                }
            }

            if history.isEmpty {
                Section {
                    Text("\(riderName) har inga tider på \(trackName) ännu.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section("Utveckling") {
                    ProgressChart(history: history)
                        .frame(height: 220)
                        .padding(.vertical, 8)
                }

                Section("Träningar") {
                    ForEach(Array(history.enumerated().reversed()), id: \.element.id) { index, entry in
                        HistoryRow(entry: entry, previous: index > 0 ? history[index - 1] : nil)
                    }
                }
            }

            Section("Rekord på \(trackName)") {
                let records = records(for: trackName, riders: riderNames)
                if records.isEmpty {
                    Text("Inga tider ännu.").foregroundStyle(.secondary)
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
        .navigationTitle("Jämför")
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
                    LineMark(x: .value("Datum", entry.session.date), y: .value("Tid", best))
                        .foregroundStyle(by: .value("Serie", String(localized: "Bästa")))
                    PointMark(x: .value("Datum", entry.session.date), y: .value("Tid", best))
                        .foregroundStyle(by: .value("Serie", String(localized: "Bästa")))
                }
                if let average = entry.stats.average {
                    LineMark(x: .value("Datum", entry.session.date), y: .value("Tid", average))
                        .foregroundStyle(by: .value("Serie", String(localized: "Snitt")))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 3]))
                }
            }
        }
        .chartForegroundStyleScale([String(localized: "Bästa"): Color.brand, String(localized: "Snitt"): Color.gray])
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
                Text("\(entry.stats.count) varv\(entry.stats.dnfCount > 0 ? " · \(entry.stats.dnfCount) DNF" : "") · snitt \(TimeFormat.lap(entry.stats.average))")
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
