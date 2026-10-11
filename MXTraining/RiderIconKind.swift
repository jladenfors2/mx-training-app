import Foundation

/// MX parts as icons for the riders. Drawn as vectors (24 × 24 grid) so they are sharp everywhere – including the PDF.
enum RiderIcon: String, Codable, CaseIterable, Identifiable {
    case tire, handlebar, piston, exhaust, sprocket, sparkPlug, helmet, goggles, brakeDisc, chain, fork, boot, fuelCan, numberPlate

    var id: String { rawValue }

    var name: String {
        switch self {
        case .tire: String(localized: "Tire", comment: "MX part (icon)")
        case .handlebar: String(localized: "Handlebar", comment: "MX part (icon)")
        case .piston: String(localized: "Piston", comment: "MX part (icon)")
        case .exhaust: String(localized: "Exhaust", comment: "MX part (icon)")
        case .sprocket: String(localized: "Sprocket", comment: "MX part (icon)")
        case .sparkPlug: String(localized: "Spark plug", comment: "MX part (icon)")
        case .helmet: String(localized: "Helmet", comment: "MX part (icon)")
        case .goggles: String(localized: "Goggles", comment: "MX part (icon)")
        case .brakeDisc: String(localized: "Brake disc", comment: "MX part (icon)")
        case .chain: String(localized: "Chain", comment: "MX part (icon)")
        case .fork: String(localized: "Fork", comment: "MX part (icon)")
        case .boot: String(localized: "Boot", comment: "MX part (icon)")
        case .fuelCan: String(localized: "Fuel can", comment: "MX part (icon)")
        case .numberPlate: String(localized: "Number plate", comment: "MX part (icon)")
        }
    }

    /// Stable fallback icon based on the name (Swift's `hashValue` changes between launches).
    static func fallback(for name: String) -> RiderIcon {
        let sum = name.normalizedKey.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return allCases[sum % allCases.count]
    }
}

extension Rider {
    var displayIcon: RiderIcon { icon ?? .fallback(for: name) }
}
