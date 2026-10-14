import SwiftUI

/// One rider at a time in full screen – big buttons and all the info. Swipe to switch riders.
struct FocusedRiderView: View {
    let rider: Rider
    let runningRun: Run?
    let otherTrackName: String?
    let stats: LapStats
    /// Finished laps on the selected track, oldest first.
    let completedRuns: [Run]
    let referenceSplits: [TimeInterval]?
    /// In a live session only the coach may start, mark DNF and cancel.
    var isCoach = true
    let onTap: () -> Void
    let onSplit: () -> Void
    let onLap: () -> Void
    let onDNF: () -> Void
    let onCancel: () -> Void
    /// Clears all of the rider's laps on the track (when the clock isn't running).
    var onClearAll: () -> Void = {}
    let onCollapse: () -> Void

    private var isRunning: Bool { runningRun != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if let run = runningRun {
                TimelineView(.periodic(from: run.start, by: 0.1)) { context in
                    Text(TimeFormat.lap(max(0, context.date.timeIntervalSince(run.start))))
                        .font(.system(size: 92, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                }
                Text(otherTrackName.map { String(localized: "Out on \($0)") } ?? String(localized: "Lap \(stats.attempts + 1) in progress"))
                    .font(.headline)
                    .opacity(0.9)
                splitList(run)
            } else {
                Text(stats.lastWasDNF ? "DNF" : TimeFormat.lap(stats.last))
                    .font(.system(size: 72, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(stats.lastWasDNF ? AnyShapeStyle(Theme.race) : stats.last == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(summary)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                lapList
            }

            Spacer(minLength: 0)

            if isRunning {
                HStack(spacing: 12) {
                    Button(action: onSplit) {
                        Label("Section time", systemImage: "flag.fill")
                            .font(.title3.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 72)
                            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.22)))
                    }
                    if isCoach {
                        Button(action: onDNF) {
                            Text("DNF")
                                .font(.title3.weight(.bold))
                                .frame(width: 104, height: 72)
                                .background(RoundedRectangle(cornerRadius: 18).fill(Color.black.opacity(0.3)))
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 12) {
                if isRunning {
                    // Lap finishes the lap and starts the next one at once.
                    Button(action: onLap) {
                        Label("Lap", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, minHeight: 116)
                            .background(RoundedRectangle(cornerRadius: 24).fill(Theme.lime))
                            .foregroundStyle(Theme.night)
                    }
                    .accessibilityLabel("New lap for \(rider.name)")
                }
                if isRunning || isCoach {
                    Button(action: onTap) {
                        Label(isRunning ? LocalizedStringKey("STOP") : LocalizedStringKey("START"), systemImage: isRunning ? "stop.fill" : "play.fill")
                            .font(.system(size: isRunning ? 30 : 34, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, minHeight: 116)
                            .background(
                                RoundedRectangle(cornerRadius: 24)
                                    .fill(isRunning ? Color.white.opacity(0.32) : Theme.lime)
                            )
                            .foregroundStyle(isRunning ? Color.white : Theme.night)
                    }
                } else {
                    Text("The coach starts")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 116)
                        .background(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.secondary.opacity(0.4)))
                }
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(isRunning ? .white : .primary)
        .background(
            RoundedRectangle(cornerRadius: 28)
                .fill(isRunning ? AnyShapeStyle(Theme.race.gradient) : AnyShapeStyle(Theme.mud.opacity(0.94)))
        )
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 44) // room for the page dots
        .animation(.snappy(duration: 0.2), value: isRunning)
    }

    private var header: some View {
        HStack(spacing: 12) {
            RiderBadge(icon: rider.displayIcon, size: 46)
            Text(rider.name)
                .font(.largeTitle.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer()
            if isCoach && (isRunning || stats.attempts > 0) {
                Button(action: isRunning ? onCancel : onClearAll) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title)
                        .symbolRenderingMode(.hierarchical)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isRunning ? Text("Clear the time for \(rider.name)") : Text("Clear all laps for \(rider.name)"))
            }
            Button(action: onCollapse) {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.title3.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.white.opacity(0.15)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Show all riders")
        }
    }

    private var summary: String {
        guard stats.attempts > 0 else { return String(localized: "No laps yet") }
        var parts = stats.count > 0 ? [String(localized: "\(stats.count) laps")] : []
        if stats.dnfCount > 0 { parts.append("\(stats.dnfCount) DNF") }
        if let best = stats.best { parts.append(String(localized: "best \(TimeFormat.lap(best))")) }
        if let average = stats.average, stats.count > 1 { parts.append(String(localized: "avg \(TimeFormat.lap(average))")) }
        return parts.joined(separator: " · ")
    }

    /// All splits on the lap in progress, with the difference from the best lap.
    @ViewBuilder
    private func splitList(_ run: Run) -> some View {
        let splits = run.splitTimes
        if !splits.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(splits.enumerated()), id: \.offset) { index, split in
                    HStack(spacing: 10) {
                        Text(TimeFormat.split(index + 1))
                            .fontWeight(.bold)
                            .frame(width: 40, alignment: .leading)
                        Text(TimeFormat.lap(split))
                            .monospacedDigit()
                        if let reference = referenceSplits, reference.indices.contains(index) {
                            let delta = split - reference[index]
                            Text(TimeFormat.delta(delta))
                                .monospacedDigit()
                                .fontWeight(.bold)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(delta <= 0 ? Theme.lime : Color.black.opacity(0.35)))
                                .foregroundStyle(delta <= 0 ? Theme.night : .white)
                        }
                    }
                    .font(.title3)
                }
            }
        }
    }

    /// The latest laps on the track, newest first.
    @ViewBuilder
    private var lapList: some View {
        if !completedRuns.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(completedRuns.enumerated().reversed().prefix(6)), id: \.element.id) { index, run in
                    HStack(spacing: 10) {
                        Text("L\(index + 1)")
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .leading)
                        if let time = run.lapTime {
                            Text(TimeFormat.lap(time))
                                .monospacedDigit()
                                .fontWeight(time == stats.best ? .bold : .regular)
                                .padding(.horizontal, time == stats.best ? 8 : 0)
                                .background {
                                    if time == stats.best { Capsule().fill(Theme.sign) }
                                }
                                .foregroundStyle(time == stats.best ? Theme.night : .primary)
                        } else {
                            Text("DNF")
                                .fontWeight(.bold)
                                .foregroundStyle(Theme.race)
                        }
                        if !run.splitTimes.isEmpty {
                            Text(run.splitTimes.map { TimeFormat.lap($0) }.joined(separator: " · "))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .font(.title3)
                }
            }
        }
    }
}
