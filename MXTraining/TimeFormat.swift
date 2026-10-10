import Foundation

/// Appens språk (svenska eller engelska) – används för datum och text som byggs i koden.
enum AppLanguage {
    static var code: String { Bundle.main.preferredLocalizations.first ?? "sv" }
    static var isSwedish: Bool { code.hasPrefix("sv") }
    static var locale: Locale { Locale(identifier: isSwedish ? "sv_SE" : "en_US") }
}

enum TimeFormat {
    /// 4:52.3 eller 48.7 (tiondelar, avrundat nedåt som ett stoppur).
    static func lap(_ t: TimeInterval) -> String {
        guard t.isFinite, t >= 0 else { return "–" }
        let tenths = Int((t * 10).rounded(.down))
        let minutes = tenths / 600
        let seconds = (tenths / 10) % 60
        let tenth = tenths % 10
        if minutes > 0 {
            return String(format: "%d:%02d.%d", minutes, seconds, tenth)
        }
        return String(format: "%d.%d", seconds, tenth)
    }

    static func lap(_ t: TimeInterval?) -> String {
        t.map { lap($0) } ?? "–"
    }

    /// Etikett för mellantid nummer `n`: M1, M2 … (engelska S1, S2 …).
    static func split(_ n: Int) -> String {
        String(localized: "M\(n)", comment: "Kort etikett för mellantid nummer n")
    }

    /// −3.2 / +1:02.4
    static func delta(_ d: TimeInterval) -> String {
        (d < 0 ? "−" : "+") + lap(abs(d))
    }
}
