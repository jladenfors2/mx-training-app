import SwiftUI

/// Shown the first time the app is opened – and via the ? button on the home screen.
struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss

    private struct Feature: Identifiable {
        let symbol: String?
        let riderIcon: RiderIcon?
        let title: String
        let text: String
        var id: String { title }
    }

    private let features: [Feature] = [
        Feature(symbol: "camera.viewfinder", riderIcon: nil, title: String(localized: "Photograph the place"),
                text: String(localized: "Start with a photo. The app reads your location, the weather and the photo and suggests conditions – wet, mud, forest, sand – and a title for today's session.")),
        Feature(symbol: nil, riderIcon: .helmet, title: String(localized: "Riders and tracks"),
                text: String(localized: "Every rider gets their own MX icon. Tracks can be photographed and described, and are recognised the next time you ride at the same place.")),
        Feature(symbol: "stopwatch", riderIcon: nil, title: String(localized: "Time riders"),
                text: String(localized: "Tap the rider's card for START. Tap Lap when the rider crosses the finish line and the next lap starts at once, or STOP to end. Several riders can be out at once and the clock keeps running even if the app is closed.")),
        Feature(symbol: "flag.fill", riderIcon: nil, title: String(localized: "Section times"),
                text: String(localized: "Tap Section time during the lap and see right away whether the rider is ahead of or behind their best lap.")),
        Feature(symbol: "xmark.octagon", riderIcon: nil, title: String(localized: "DNF and undo"),
                text: String(localized: "DNF when someone doesn't finish, ✕ to clear a time that went wrong – or all of a rider's laps – and the undo arrow if you tapped by mistake.")),
        Feature(symbol: "tablecells", riderIcon: nil, title: String(localized: "Results"),
                text: String(localized: "Lap times, best and average, comparison with last time, sector times and ideal lap – the sum of the rider's best sectors.")),
        Feature(symbol: "square.and.arrow.up", riderIcon: nil, title: String(localized: "Share"),
                text: String(localized: "Send the results as a PDF to the group chat, or share the times with friends who have MX Training so they end up in their app.")),
        Feature(symbol: "chart.xyaxis.line", riderIcon: nil, title: String(localized: "Compare over time"),
                text: String(localized: "Follow progress per rider and track with a chart and a record list.")),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: "stopwatch.fill")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 68, height: 68)
                        .background(Circle().fill(Color.brand))
                    Text("Welcome to MX Training")
                        .font(.largeTitle.bold())
                    Text("MX Training is the app for anyone who wants to develop their riding. Racing the clock with your friends makes training more fun – push each other and find where the times can come down.")
                        .font(.title3)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Good luck! Here is a short tour of the features.")
                        .font(.body)
                        .foregroundStyle(Theme.sand)
                }
                .padding(.top, 24)

                VStack(spacing: 10) {
                    ForEach(features) { feature in
                        HStack(alignment: .top, spacing: 14) {
                            Group {
                                if let icon = feature.riderIcon {
                                    RiderBadge(icon: icon, size: 36)
                                } else if let symbol = feature.symbol {
                                    Image(systemName: symbol)
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(Color.brand)
                                        .frame(width: 36, height: 36)
                                        .background(Circle().fill(Color.brand.opacity(0.16)))
                                }
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(feature.title)
                                    .font(.headline)
                                Text(feature.text)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.card))
                    }
                }

                Button {
                    dismiss()
                } label: {
                    Text("Get started")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 20)
        }
        .background { MediaBackground() }
    }
}
