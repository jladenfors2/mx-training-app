import Foundation

/// The app's language (Swedish or English) – used for dates and text built in code.
enum AppLanguage {
    static var code: String { Bundle.main.preferredLocalizations.first ?? "en" }
    static var isSwedish: Bool { code.hasPrefix("sv") }
    static var locale: Locale { Locale(identifier: isSwedish ? "sv_SE" : "en_US") }
}

enum TimeFormat {
    /// 4:52.3 or 48.7 (tenths, rounded down like a stopwatch).
    static func lap(_ t: TimeInterval) -> String {
        // The upper limit (about 30 years) keeps `Int` from overflowing.
        guard t >= 0, t < 1_000_000_000 else { return "–" }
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

    /// Label for split number `n`: S1, S2 … (Swedish M1, M2 …).
    static func split(_ n: Int) -> String {
        String(localized: "S\(n)", comment: "Short label for split number n")
    }

    /// −3.2 / +1:02.4
    static func delta(_ d: TimeInterval) -> String {
        (d < 0 ? "−" : "+") + lap(abs(d))
    }
}
