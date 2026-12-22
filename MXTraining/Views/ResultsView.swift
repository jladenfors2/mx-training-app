import SwiftUI

struct ResultsView: View {
    @Environment(Store.self) private var store
    let sessionID: UUID

    @State private var sharedFile: SharedFile?
    @State private var exportError: String?

    var body: some View {
        if let session = store.session(sessionID) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if session.site != nil || session.trimmedNotes != nil {
                        SessionHeader(session: session)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(session.date.formatted(date: .complete, time: .shortened))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("\(session.riders.count) riders · \(session.tracks.count) tracks · \(session.completedRunCount) laps")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    AddToPlannerCard(session: session)

                    if session.tracks.count > 1 {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Overview – best time per track")
                                .font(.title3.bold())
                            OverviewTable(session: session)
                        }
                    }

                    ForEach(session.tracks) { track in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(track.name)
                                .font(.title3.bold())
                            if let photo = track.photoFileName {
                                SessionPhoto(fileName: photo)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 170)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            if let notes = track.trimmedNotes {
                                Text(notes)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            TrackTable(session: session, track: track)
                            SectorTable(session: session, track: track)
                        }
                    }

                    ResultsFootnote()

                    Button {
                        sharePDF(session)
                    } label: {
                        HStack {
                            Image(systemName: "doc.richtext")
                            Text("Share results as PDF")
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)

                    Button {
                        shareTimes(session)
                    } label: {
                        HStack {
                            Image(systemName: "person.2.fill")
                            Text("Share times with friends")
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                }
                .padding()
            }
            .sheet(item: $sharedFile) { file in
                ActivityView(items: file.text.map { [$0, file.url] } ?? [file.url])
                    .presentationDetents([.medium, .large])
            }
            .alert("Couldn't create PDF", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(exportError ?? "")
            }
            .background { MediaBackground() }
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu("Share", systemImage: "square.and.arrow.up") {
                        Button("Share as PDF", systemImage: "doc.richtext") { sharePDF(session) }
                        Button("Share times with friends", systemImage: "person.2.fill") { shareTimes(session) }
                        let export = CSVExport(session: session)
                        ShareLink(item: export, preview: SharePreview(export.fileName)) {
                            Label("Export CSV", systemImage: "tablecells")
                        }
                    }
                    NavigationLink {
                        EditSessionView(sessionID: sessionID)
                    } label: {
                        Text("Edit")
                    }
                }
            }
        } else {
            ContentUnavailableView("The session no longer exists", systemImage: "questionmark.folder")
        }
    }

    /// Readable text with tracks and times + an `.mxtraining` file that friends with the app can open.
    private func shareTimes(_ session: TrainingSession) {
        do {
            sharedFile = SharedFile(url: try SessionSharing.writeFile(for: session), text: SessionSharing.summary(session))
        } catch {
            exportError = error.localizedDescription
        }
    }

    private func sharePDF(_ session: TrainingSession) {
        do {
            sharedFile = SharedFile(url: try PDFReport.write(session: session, store: store))
        } catch {
            exportError = error.localizedDescription
        }
    }
}

struct SharedFile: Identifiable {
    let url: URL
    /// Text sent together with the file (e.g. in a message).
    var text: String?
    var id: URL { url }
}

private struct SessionHeader: View {
    let session: TrainingSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let photo = session.site?.photoFileName {
                SessionPhoto(fileName: photo)
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            SiteDetails(session: session)
        }
    }
}

/// Place, weather, conditions and description – used both in the app and in the PDF.
struct SiteDetails: View {
    let session: TrainingSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let place = session.site?.placeName {
                Label {
                    Text(place)
                } icon: {
                    Image(systemName: "mappin.and.ellipse").foregroundStyle(Color.brand)
                }
                .font(.subheadline.weight(.medium))
            }
            if let weather = session.site?.weather {
                Label(weather.summary, systemImage: "thermometer.medium")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                WeatherAttribution()
            }
            if !session.conditions.isEmpty {
                ConditionBadges(conditions: session.conditions)
            }
            if let notes = session.trimmedNotes {
                Text(notes)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Attribution required by Open-Meteo's licence (CC BY 4.0) wherever the weather is shown.
struct WeatherAttribution: View {
    var body: some View {
        Link(destination: URL(string: "https://open-meteo.com/")!) {
            Text("Weather data: Open-Meteo.com")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .underline()
        }
    }
}

struct ResultsFootnote: View {
    var body: some View {
        Text("DNF = the rider did not finish the lap. DNF laps are not counted in best time or average.\n\nΔ prev = difference between today's best time and the best time the last time the rider rode a track with the same name.")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}

extension EnvironmentValues {
    /// Set when views are rendered to PDF – tables must not be inside scroll views then.
    @Entry var isPrinting = false
}

// MARK: - Tables

private struct TableCard<Content: View>: View {
    @Environment(\.isPrinting) private var isPrinting
    @ViewBuilder let content: Content

    var body: some View {
        if isPrinting {
            content
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.96)))
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                content
                    .padding(14)
            }
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.card))
        }
    }
}

struct OverviewTable: View {
    let session: TrainingSession

    var body: some View {
        let fastest: [UUID: TimeInterval] = Dictionary(uniqueKeysWithValues: session.tracks.compactMap { track in
            session.riders.compactMap { session.stats(rider: $0.id, track: track.id).best }.min().map { (track.id, $0) }
        })

        TableCard {
            Grid(alignment: .trailing, horizontalSpacing: 18, verticalSpacing: 10) {
                GridRow {
                    Text(String(localized: "rider.single", defaultValue: "Rider", comment: "A single rider – column header/picker")).gridColumnAlignment(.leading)
                    ForEach(session.tracks) { Text($0.name) }
                    Text("Laps")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

                Divider()

                ForEach(session.riders) { rider in
                    GridRow {
                        RiderName(rider: rider)
                            .fontWeight(.medium)
                            .gridColumnAlignment(.leading)
                        ForEach(session.tracks) { track in
                            let best = session.stats(rider: rider.id, track: track.id).best
                            TimeCell(time: best, highlight: best != nil && best == fastest[track.id] ? .fastest : .none)
                        }
                        Text("\(session.runs.filter { $0.riderID == rider.id && !$0.isRunning }.count)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct TrackTable: View {
    @Environment(Store.self) private var store
    @Environment(\.isPrinting) private var isPrinting
    let session: TrainingSession
    let track: Track

    private struct Row: Identifiable {
        let rider: Rider
        let runs: [Run]
        let stats: LapStats
        let previousBest: TimeInterval?
        var id: UUID { rider.id }
    }

    var body: some View {
        let rows = session.riders
            .map { rider in
                Row(
                    rider: rider,
                    runs: session.completedRuns(rider: rider.id, track: track.id),
                    stats: session.stats(rider: rider.id, track: track.id),
                    previousBest: store.previousBest(riderName: rider.name, trackName: track.name, before: session)
                )
            }
            .sorted { ($0.stats.best ?? .infinity) < ($1.stats.best ?? .infinity) }
        let maxLaps = rows.map(\.stats.attempts).max() ?? 0
        let fastest = rows.compactMap(\.stats.best).min()

        if maxLaps == 0 {
            Text("No times on this track.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(isPrinting ? Color(white: 0.96) : Theme.card))
        } else {
            TableCard {
                Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow {
                        Text("#")
                        Text(String(localized: "rider.single", defaultValue: "Rider", comment: "A single rider – column header/picker")).gridColumnAlignment(.leading)
                        ForEach(1...maxLaps, id: \.self) { Text("L\($0)") }
                        Text("Best")
                        Text("Average")
                        Text("Δ prev")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                    Divider()

                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        GridRow {
                            Text(row.stats.best == nil ? "" : "\(index + 1)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            RiderName(rider: row.rider)
                                .fontWeight(.medium)
                                .gridColumnAlignment(.leading)
                            ForEach(0..<maxLaps, id: \.self) { lap in
                                if lap < row.stats.laps.count {
                                    VStack(alignment: .trailing, spacing: 1) {
                                        if let time = row.stats.laps[lap] {
                                            TimeCell(time: time, highlight: time == row.stats.best ? .personalBest : .none)
                                        } else {
                                            Text("DNF")
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.red)
                                        }
                                        ForEach(Array(row.runs[lap].splitTimes.enumerated()), id: \.offset) { _, split in
                                            Text(TimeFormat.lap(split))
                                                .font(.caption2)
                                                .monospacedDigit()
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                } else {
                                    Text("")
                                }
                            }
                            TimeCell(time: row.stats.best, highlight: row.stats.best != nil && row.stats.best == fastest ? .fastest : .bold)
                            TimeCell(time: row.stats.average, highlight: .none)
                                .foregroundStyle(.secondary)
                            DeltaCell(best: row.stats.best, previous: row.previousBest)
                        }
                    }
                }
            }
        }
    }
}

/// Best time per sector (between the splits) and ideal lap per rider.
struct SectorTable: View {
    let session: TrainingSession
    let track: Track

    private struct Row: Identifiable {
        let rider: Rider
        let sectors: SectorStats
        let best: TimeInterval?
        var id: UUID { rider.id }
    }

    var body: some View {
        if let count = session.sectorCount(track: track.id) {
            let rows = session.riders
                .map { Row(rider: $0, sectors: session.sectorStats(rider: $0.id, track: track.id, sectorCount: count), best: session.stats(rider: $0.id, track: track.id).best) }
                .filter { $0.sectors.best.contains { $0 != nil } }
                .sorted { ($0.sectors.ideal ?? .infinity) < ($1.sectors.ideal ?? .infinity) }
            let fastest = (0..<count).map { i in rows.compactMap { $0.sectors.best[i] }.min() }
            let fastestIdeal = rows.compactMap(\.sectors.ideal).min()

            VStack(alignment: .leading, spacing: 6) {
                Label("Sectors", systemImage: "flag.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                TableCard {
                    Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 10) {
                        GridRow {
                            Text(String(localized: "rider.single", defaultValue: "Rider", comment: "A single rider – column header/picker")).gridColumnAlignment(.leading)
                            ForEach(0..<count, id: \.self) { i in
                                Text(i == count - 1 ? String(localized: "\(TimeFormat.split(i))–finish") : "\(i == 0 ? "Start" : TimeFormat.split(i))–\(TimeFormat.split(i + 1))")
                            }
                            Text("Ideal")
                            Text("Best lap")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                        Divider()

                        ForEach(rows) { row in
                            GridRow {
                                RiderName(rider: row.rider)
                                    .fontWeight(.medium)
                                    .gridColumnAlignment(.leading)
                                ForEach(0..<count, id: \.self) { i in
                                    let time = row.sectors.best[i]
                                    TimeCell(time: time, highlight: time != nil && time == fastest[i] ? .fastest : .none)
                                }
                                TimeCell(time: row.sectors.ideal, highlight: row.sectors.ideal != nil && row.sectors.ideal == fastestIdeal ? .fastest : .bold)
                                TimeCell(time: row.best, highlight: .none)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Text("Ideal lap = the sum of the rider's best sectors.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct TimeCell: View {
    enum Highlight { case none, bold, personalBest, fastest }

    let time: TimeInterval?
    let highlight: Highlight

    var body: some View {
        Text(TimeFormat.lap(time))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .fontWeight(highlight == .none ? .regular : .semibold)
            .padding(.horizontal, highlight == .fastest ? 6 : 0)
            .padding(.vertical, highlight == .fastest ? 2 : 0)
            .modifier(DarkTextOnSign(isOn: highlight == .fastest))
            .background {
                if highlight == .fastest {
                    // Like the yellow START SP1 sign.
                    Capsule().fill(Theme.sign)
                }
            }
            .underline(highlight == .personalBest)
    }
}

/// Dark text on the yellow badge – otherwise the colour is inherited (e.g. grey in the average column).
private struct DarkTextOnSign: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn {
            content.foregroundStyle(Theme.night)
        } else {
            content
        }
    }
}

private struct DeltaCell: View {
    let best: TimeInterval?
    let previous: TimeInterval?

    var body: some View {
        if let best, let previous {
            let delta = best - previous
            Text(TimeFormat.delta(delta))
                .monospacedDigit()
                .fontWeight(.semibold)
                .foregroundStyle(delta < 0 ? .green : (delta > 0 ? .red : .secondary))
        } else {
            Text("–").foregroundStyle(.tertiary)
        }
    }
}
