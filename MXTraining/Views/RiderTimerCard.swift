import SwiftUI

/// Ett stort tryckbart kort per åkare: tryck för start, tryck igen för stopp.
/// Medan åkaren är ute finns även knappar för mellantid och DNF.
struct RiderTimerCard: View {
    let rider: Rider
    let runningRun: Run?
    /// Satt om åkaren kör en annan bana än den som är vald.
    let otherTrackName: String?
    let stats: LapStats
    /// Mellantiderna från åkarens bästa varv på banan – för att jämföra live.
    let referenceSplits: [TimeInterval]?
    let onTap: () -> Void
    let onSplit: () -> Void
    let onDNF: () -> Void
    let onCancel: () -> Void
    let onExpand: () -> Void

    private var isRunning: Bool { runningRun != nil }
    private let buttonHeight: CGFloat = 42
    private let dnfWidth: CGFloat = 56

    private var summary: String {
        guard stats.attempts > 0 else { return String(localized: "Inga varv än") }
        var parts = stats.count > 0 ? [String(localized: "\(stats.count) varv")] : []
        if stats.dnfCount > 0 { parts.append("\(stats.dnfCount) DNF") }
        if let best = stats.best { parts.append(String(localized: "bäst \(TimeFormat.lap(best))")) }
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
                        HStack(spacing: 5) {
                            Image(systemName: "flag.fill")
                            Text("Mellantid")
                        }
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: buttonHeight)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.22)))
                    }
                    .accessibilityLabel("Mellantid för \(rider.name)")

                    Button(action: onDNF) {
                        Text("DNF")
                            .font(.headline)
                            .frame(width: dnfWidth, height: buttonHeight)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.3)))
                    }
                    .accessibilityLabel("\(rider.name) bröt varvet (DNF)")
                }
                .buttonStyle(PressScaleStyle())
            }

            Button(action: onTap) {
                Label(isRunning ? LocalizedStringKey("STOPP") : LocalizedStringKey("START"), systemImage: isRunning ? "stop.fill" : "play.fill")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: buttonHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(isRunning ? Color.white.opacity(0.32) : Theme.lime)
                    )
                    .foregroundStyle(isRunning ? Color.white : Theme.night)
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
                if isRunning {
                    Button(action: onCancel) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.white)
                            .padding(10)
                    }
                    .accessibilityLabel("Avbryt tiden för \(rider.name)")
                }
                Button(action: onExpand) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isRunning ? .white : .secondary)
                        .padding(12)
                }
                .accessibilityLabel("Visa \(rider.name) i helskärm")
            }
        }
        .animation(.snappy(duration: 0.2), value: isRunning)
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
            .padding(.trailing, isRunning ? 66 : 30)

            if let run = runningRun {
                TimelineView(.periodic(from: run.start, by: 0.1)) { context in
                    Text(TimeFormat.lap(max(0, context.date.timeIntervalSince(run.start))))
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Text(otherTrackName.map { String(localized: "Ute på \($0)") } ?? String(localized: "Varv \(stats.attempts + 1) pågår"))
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

/// "M2 2:31.4 −0.8" – senaste mellantiden och skillnaden mot åkarens bästa varv vid samma punkt.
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
