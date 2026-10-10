import Foundation

/// MX-delar som ikoner för åkarna. Ritas som vektorer (24 × 24-rutnät) så att de blir skarpa överallt – även i PDF:en.
enum RiderIcon: String, Codable, CaseIterable, Identifiable {
    case tire, handlebar, piston, exhaust, sprocket, sparkPlug, helmet, goggles, brakeDisc, chain, fork, boot, fuelCan, numberPlate

    var id: String { rawValue }

    var name: String {
        switch self {
        case .tire: String(localized: "Däck", comment: "MX-del (ikon)")
        case .handlebar: String(localized: "Styre", comment: "MX-del (ikon)")
        case .piston: String(localized: "Kolv", comment: "MX-del (ikon)")
        case .exhaust: String(localized: "Avgasrör", comment: "MX-del (ikon)")
        case .sprocket: String(localized: "Drev", comment: "MX-del (ikon)")
        case .sparkPlug: String(localized: "Tändstift", comment: "MX-del (ikon)")
        case .helmet: String(localized: "Hjälm", comment: "MX-del (ikon)")
        case .goggles: String(localized: "Glasögon", comment: "MX-del (ikon)")
        case .brakeDisc: String(localized: "Bromsskiva", comment: "MX-del (ikon)")
        case .chain: String(localized: "Kedja", comment: "MX-del (ikon)")
        case .fork: String(localized: "Gaffel", comment: "MX-del (ikon)")
        case .boot: String(localized: "Stövel", comment: "MX-del (ikon)")
        case .fuelCan: String(localized: "Bensindunk", comment: "MX-del (ikon)")
        case .numberPlate: String(localized: "Nummerlapp", comment: "MX-del (ikon)")
        }
    }

    /// Stabil reservikon utifrån namnet (Swifts `hashValue` ändras mellan körningar).
    static func fallback(for name: String) -> RiderIcon {
        let sum = name.normalizedKey.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return allCases[sum % allCases.count]
    }
}

extension Rider {
    var displayIcon: RiderIcon { icon ?? .fallback(for: name) }
}
