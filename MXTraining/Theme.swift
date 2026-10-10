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

    /// Appens orange (#EE5A1F). `Color.accentColor` blir systemblå när vyer ritas till PDF.
    static let brand = Color("AccentColor")
}

/// Färger hämtade ur bilder och filmer från träningarna:
/// grus, sand, lera och tallskog – plus orange handskydd, röd tröja,
/// grön Kawasaki och den gula START SP1-skylten.
enum Theme {
    /// Nästan svart jordbrun – bakgrund.
    static let night = Color(hex: 0x171412)
    /// Mörk lera – kort och listrader.
    static let mud = Color(hex: 0x2A2824)
    static let dust = Color(hex: 0x938877)
    static let sand = Color(hex: 0xB6AC95)
    static let pine = Color(hex: 0x434539)
    /// Röd tröja – klockan går.
    static let race = Color(hex: 0xD32F2F)
    /// Grön Kawasaki – start.
    static let lime = Color(hex: 0x6CC24A)
    /// Gul startskylt – snabbaste tid.
    static let sign = Color(hex: 0xE8D83A)

    /// Kort och listrader ovanpå den rörliga bakgrunden.
    static let card = Color(hex: 0x2A2824, opacity: 0.84)
}

/// Lista/formulär med den rörliga bakgrunden bakom och halvgenomskinliga rader.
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
