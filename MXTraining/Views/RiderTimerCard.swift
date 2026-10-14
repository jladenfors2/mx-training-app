import SwiftUI

/// One big tappable card per rider: tap to start, tap again to stop.
/// While the rider is out there are also buttons for section time, lap and DNF.
/// Lap finishes the lap and starts the next one at once.
struct RiderTimerCard: View {
    let rider: Rider
    let runningRun: Run?
    /// Set if the rider is out on a different track than the selected one.
    let otherTrackName: String?
    let stats: LapStats
    /// The splits from the rider's best lap on the track – for live comparison.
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
    let onExpand: () -> Void

    private var isRunning: Bool { runningRun != nil }
    /// ✕ clears the running time, or all laps on the track when the clock isn't running. Coach only.
    private var showsClear: Bool { isCoach && (isRunning || stats.attempts > 0) }
    private let buttonHeight: CGFloat = 42
    private let dnfWidth: CGFloat = 56

    private var summary: String {
        guard stats.attempts > 0 else { return String(localized: "No laps yet") }
        var parts = stats.count > 0 ? [String(localized: "\(stats.count) laps")] : []
        if stats.dnfCount > 0 { parts.append("\(stats.dnfCount) DNF") }
        if let best = stats.best { parts.append(String(localized: "best \(TimeFormat.lap(best))")) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onTap) {
                info
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())

            Spacer(minLength: 0)

            if isRunning {
                HStack(spacing: 8) {
                    Button(action: onSplit) {
                        HStack(spacing: 4) {
                            Image(systemName: "flag.fill")
                            Text("Section time")
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: buttonHeight)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.22)))
                    }
                    .accessibilityLabel("Section time for \(rider.name)")

                    if isCoach {
                        Button(action: onDNF) {
                            Text("DNF")
                                .font(.headline)
                                .frame(width: dnfWidth, height: buttonHeight)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.3)))
                        }
                        .accessibilityLabel("\(rider.name) did not finish the lap (DNF)")
                    }
                }
                .buttonStyle(PressScaleStyle())
            }

            HStack(spacing: 8) {
                if isRunning {
                    Button(action: onLap) {
                        Label("Lap", systemImage: "arrow.triangle.2.circlepath")
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 6)
                            .frame(maxWidth: .infinity, minHeight: buttonHeight)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.lime))
                            .foregroundStyle(Theme.night)
                    }
                    .accessibilityLabel("New lap for \(rider.name)")
                }
                if isRunning {
                    // STOP as a square button the size of DNF, so Lap gets the room.
                    Button(action: onTap) {
                        Image(systemName: "stop.fill")
                            .font(.headline)
                            .frame(width: dnfWidth, height: buttonHeight)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.32)))
                            .foregroundStyle(.white)
                    }
                    .accessibilityLabel(Text("STOP"))
                } else if !isCoach {
                    Text("The coach starts")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: buttonHeight)
                        .background(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.4)))
                } else {
                    Button(action: onTap) {
                        Label("START", systemImage: "play.fill")
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 6)
                            .frame(maxWidth: .infinity, minHeight: buttonHeight)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.lime))
                            .foregroundStyle(Theme.night)
                    }
                }
            }
            .buttonStyle(PressScaleStyle())
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
        .foregroundStyle(isRunning ? .white : .primary)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(isRunning ? AnyShapeStyle(Theme.race.gradient) : AnyShapeStyle(Theme.mud.opacity(0.92)))
        )
        .overlay(alignment: .topTrailing) {
            HStack(spacing: 0) {
                if showsClear {
                    Button(action: isRunning ? onCancel : onClearAll) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(isRunning ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                            .padding(10)
                    }
                    .accessibilityLabel(isRunning ? Text("Clear the time for \(rider.name)") : Text("Clear all laps for \(rider.name)"))
                }
                Button(action: onExpand) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isRunning ? .white : .secondary)
                        .padding(12)
                }
                .accessibilityLabel("Show \(rider.name) full screen")
            }
        }
        .animation(.snappy(duration: 0.2), value: isRunning)
        // Long press: clear a time started by mistake.
        .contextMenu {
            if isRunning && isCoach {
                Button("Clear the time", systemImage: "xmark.circle", role: .destructive, action: onCancel)
            }
            if !isRunning && isCoach && stats.attempts > 0 {
                Button("Clear all laps", systemImage: "xmark.bin", role: .destructive, action: onClearAll)
            }
        }
    }

    @ViewBuilder
    private var info: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                RiderBadge(icon: rider.displayIcon, size: 26)
                Text(rider.name)
                    .font(.headline)
                    .lineLimit(1)
            }
            .padding(.trailing, showsClear ? 66 : 30)

            if let run = runningRun {
                TimelineView(.periodic(from: run.start, by: 0.1)) { context in
                    Text(TimeFormat.lap(max(0, context.date.timeIntervalSince(run.start))))
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Text(otherTrackName.map { String(localized: "Out on \($0)") } ?? String(localized: "Lap \(stats.attempts + 1) in progress"))
                    .font(.caption.weight(.medium))
                    .opacity(0.9)
                if let split = run.splitTimes.last {
                    LatestSplit(
                        number: run.splitTimes.count,
                        time: split,
                        reference: referenceSplits.flatMap { $0.indices.contains(run.splitTimes.count - 1) ? $0[run.splitTimes.count - 1] : nil }
                    )
                }
            } else {
                Text(stats.lastWasDNF ? "DNF" : TimeFormat.lap(stats.last))
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(stats.lastWasDNF ? AnyShapeStyle(Theme.race) : stats.last == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// "S2 2:31.4 −0.8" – the latest split and the difference from the rider's best lap at the same point.
private struct LatestSplit: View {
    let number: Int
    let time: TimeInterval
    let reference: TimeInterval?

    var body: some View {
        HStack(spacing: 6) {
            Text(TimeFormat.split(number))
                .fontWeight(.bold)
            Text(TimeFormat.lap(time))
                .monospacedDigit()
            if let reference {
                let delta = time - reference
                Text(TimeFormat.delta(delta))
                    .monospacedDigit()
                    .fontWeight(.bold)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(delta <= 0 ? Theme.lime : Color.black.opacity(0.35)))
                    .foregroundStyle(delta <= 0 ? Theme.night : .white)
            }
        }
        .font(.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
