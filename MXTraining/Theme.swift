import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// The app's orange (#EE5A1F). `Color.accentColor` turns system blue when views are rendered to PDF.
    static let brand = Color("AccentColor")
}

/// Colours taken from photos and videos of the sessions:
/// gravel, sand, mud and pine forest – plus orange hand guards, a red jersey,
/// a green Kawasaki and the yellow START SP1 sign.
enum Theme {
    /// Almost black earth brown – background.
    static let night = Color(hex: 0x171412)
    /// Dark mud – cards and list rows.
    static let mud = Color(hex: 0x2A2824)
    static let dust = Color(hex: 0x938877)
    static let sand = Color(hex: 0xB6AC95)
    static let pine = Color(hex: 0x434539)
    /// Red jersey – the clock is running, or a planned practice is ridden.
    static let race = Color(hex: 0xD32F2F)
    /// Green Kawasaki – start.
    static let lime = Color(hex: 0x6CC24A)
    /// Yellow start sign – fastest time.
    static let sign = Color(hex: 0xE8D83A)

    /// Cards and list rows on top of the moving background.
    static let card = Color(hex: 0x2A2824, opacity: 0.84)
}

/// List/form with the moving background behind it and semi-transparent rows.
struct ThemedList<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        List {
            content.listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background { MediaBackground() }
    }
}
