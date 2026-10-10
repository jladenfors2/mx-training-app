import SwiftUI

/// Visas första gången appen öppnas – och via ?-knappen på startsidan.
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
        Feature(symbol: "camera.viewfinder", riderIcon: nil, title: String(localized: "Fota platsen"),
                text: String(localized: "Börja med en bild. Appen läser av position, väder och bild och föreslår förhållanden – blött, lera, skog, sand – och en titel för dagens träning.")),
        Feature(symbol: nil, riderIcon: .helmet, title: String(localized: "Åkare och banor"),
                text: String(localized: "Varje åkare får en egen MX-ikon. Banorna kan fotas och beskrivas, och känns igen nästa gång ni kör på samma plats.")),
        Feature(symbol: "stopwatch", riderIcon: nil, title: String(localized: "Ta tid"),
                text: String(localized: "Tryck på åkarens kort för START och igen för STOPP. Flera kan vara ute samtidigt och klockan fortsätter gå även om appen stängs.")),
        Feature(symbol: "flag.fill", riderIcon: nil, title: String(localized: "Mellantider"),
                text: String(localized: "Tryck Mellantid under varvet och se direkt om åkaren ligger före eller efter sitt bästa varv.")),
        Feature(symbol: "xmark.octagon", riderIcon: nil, title: String(localized: "DNF och ångra"),
                text: String(localized: "DNF när någon bryter, ✕ om tiden blev fel och ångra-pilen om du råkade trycka fel.")),
        Feature(symbol: "tablecells", riderIcon: nil, title: String(localized: "Resultat"),
                text: String(localized: "Varvtider, bästa och snitt, jämförelse mot förra gången, sektortider och idealvarv – summan av åkarens bästa sektorer.")),
        Feature(symbol: "square.and.arrow.up", riderIcon: nil, title: String(localized: "Dela"),
                text: String(localized: "Skicka resultatet som PDF till gruppchatten, eller dela tiderna med kompisar som har MX Training så hamnar de i deras app.")),
        Feature(symbol: "chart.xyaxis.line", riderIcon: nil, title: String(localized: "Jämför över tid"),
                text: String(localized: "Följ utvecklingen per åkare och bana med graf och rekordlista.")),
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
                    Text("Välkommen till MX Training")
                        .font(.largeTitle.bold())
                    Text("MX Training är appen för dig som vill utveckla din körning. Att köra mot klockan med kompisarna gör träningen roligare – pusha varandra och hitta var tiderna kan plockas ner.")
                        .font(.title3)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Lycka till! Här är en kort genomgång av funktionerna.")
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
                    Text("Kom igång")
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
