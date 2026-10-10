import Foundation

/// Förhållanden under en träning – föreslås från bild, väder och klockslag men kan ändras.
enum Condition: String, Codable, CaseIterable, Identifiable {
    case day, evening, dry, wet, rain, mud, sand, gravel, rocks, roots, forest, jumps, hills, water, snow, open

    var id: String { rawValue }

    var label: String {
        switch self {
        case .day: String(localized: "Dag", comment: "Förhållande")
        case .evening: String(localized: "Kväll", comment: "Förhållande")
        case .dry: String(localized: "Torrt", comment: "Förhållande")
        case .wet: String(localized: "Blött", comment: "Förhållande")
        case .rain: String(localized: "Regn", comment: "Förhållande")
        case .mud: String(localized: "Lera", comment: "Förhållande")
        case .sand: String(localized: "Sand", comment: "Förhållande")
        case .gravel: String(localized: "Grus", comment: "Förhållande")
        case .rocks: String(localized: "Sten", comment: "Förhållande")
        case .roots: String(localized: "Rötter", comment: "Förhållande")
        case .forest: String(localized: "Skog", comment: "Förhållande")
        case .jumps: String(localized: "Hopp", comment: "Förhållande")
        case .hills: String(localized: "Backar", comment: "Förhållande")
        case .water: String(localized: "Vatten", comment: "Förhållande")
        case .snow: String(localized: "Snö", comment: "Förhållande")
        case .open: String(localized: "Öppen mark", comment: "Förhållande")
        }
    }

    var symbol: String {
        switch self {
        case .day: "sun.max.fill"
        case .evening: "moon.stars.fill"
        case .dry: "sun.dust.fill"
        case .wet: "drop.fill"
        case .rain: "cloud.rain.fill"
        case .mud: "shoeprints.fill"
        case .sand: "aqi.medium"
        case .gravel: "circle.grid.3x3.fill"
        case .rocks: "mountain.2.fill"
        case .roots: "leaf.fill"
        case .forest: "tree.fill"
        case .jumps: "arrow.up.right"
        case .hills: "chart.line.uptrend.xyaxis"
        case .water: "water.waves"
        case .snow: "snowflake"
        case .open: "sun.horizon.fill"
        }
    }

    /// Förhållande som inte kan gälla samtidigt.
    var opposite: Condition? {
        switch self {
        case .day: .evening
        case .evening: .day
        case .dry: .wet
        case .wet: .dry
        default: nil
        }
    }

    var titleWord: String {
        self == .open ? String(localized: "öppet", comment: "Förhållande i titel") : label.lowercased(with: AppLanguage.locale)
    }

    /// Vilka förhållanden som är viktigast att ha med i titeln.
    static let titleOrder: [Condition] = [.wet, .dry, .rain, .snow, .mud, .sand, .gravel, .rocks, .roots, .forest, .jumps, .hills, .water, .open]

    static func sorted(_ conditions: some Sequence<Condition>) -> [Condition] {
        let set = Set(conditions)
        return allCases.filter(set.contains)
    }
}

struct WeatherInfo: Codable, Hashable {
    var temperature: Double
    var precipitationLast24h: Double
    var currentPrecipitation: Double
    var weatherCode: Int
    var isDay: Bool

    var summary: String {
        let rain = precipitationLast24h.formatted(.number.precision(.fractionLength(0...1)))
        return String(localized: "\(Int(temperature.rounded()))° · \(rain) mm nederbörd senaste dygnet")
    }

    /// WMO-väderkoder för regn, duggregn och åska.
    var isRaining: Bool {
        currentPrecipitation > 0.1
            || (51...67).contains(weatherCode)
            || (80...82).contains(weatherCode)
            || weatherCode >= 95
    }

    var isSnowing: Bool {
        (71...77).contains(weatherCode) || (85...86).contains(weatherCode)
    }
}

/// Platsen och förhållandena för en träning.
struct SiteInfo: Codable, Hashable {
    var conditions: [Condition] = []
    var placeName: String?
    var latitude: Double?
    var longitude: Double?
    var weather: WeatherInfo?
    var photoFileName: String?
}

enum TitleBuilder {
    /// "Kvällspass i Täby · blött, lera, skog · 9 oktober"
    static func make(conditions: Set<Condition>, placeName: String?, date: Date) -> String {
        let evening = conditions.contains(.evening)
        let head: String
        if let place = placeName?.trimmed, !place.isEmpty {
            head = evening ? String(localized: "Kvällspass i \(place)") : String(localized: "Dagspass i \(place)")
        } else {
            head = evening ? String(localized: "Kvällspass") : String(localized: "Dagspass")
        }
        // "Regn" säger inget mer om underlaget än "blött" – ge plats åt terrängen i stället.
        let words = Condition.titleOrder
            .filter { conditions.contains($0) && !($0 == .rain && conditions.contains(.wet)) }
            .prefix(3)
            .map(\.titleWord)
        let day = date.formatted(.dateTime.day().month(.wide).locale(AppLanguage.locale))
        return ([head] + (words.isEmpty ? [] : [words.joined(separator: ", ")]) + [day])
            .joined(separator: " · ")
    }
}

enum ConditionInference {
    /// Tolkar bildetiketter från Apple Vision, väder och klockslag till förhållanden.
    /// - Parameters:
    ///   - labels: Vision-etikett → konfidens (0–1).
    ///   - brightness: bildens genomsnittliga ljushet (0–1).
    static func conditions(
        labels: [String: Float],
        weather: WeatherInfo?,
        brightness: Double?,
        date: Date,
        calendar: Calendar = .current
    ) -> Set<Condition> {
        func seen(_ identifiers: [String], _ threshold: Float = 0.3) -> Bool {
            identifiers.contains { (labels[$0] ?? 0) >= threshold }
        }

        var result = Set<Condition>()

        // Dag eller kväll
        let hour = calendar.component(.hour, from: date)
        let darkPhoto = (brightness ?? 1) < 0.18 || seen(["night_sky"])
        let evening = weather.map { !$0.isDay } == true || hour >= 18 || hour < 5 || darkPhoto
        result.insert(evening ? .evening : .day)

        // Terräng från bilden
        if seen(["sand", "sand_dune", "desert", "beach"], 0.25) { result.insert(.sand) }
        if seen(["forest", "jungle", "tree", "moss", "wood_natural"]) { result.insert(.forest) }
        if seen(["rocks", "cliff", "rock_climbing"]) { result.insert(.rocks) }
        if seen(["hill", "mountain"]) { result.insert(.hills) }
        if seen(["water_body", "river", "lake", "waterways", "waterfall"], 0.35) { result.insert(.water) }
        if seen(["snow"]) { result.insert(.snow) }
        if seen(["grass"]) && !result.contains(.forest) { result.insert(.open) }

        // Blött eller torrt – vädret är säkrare än bilden
        let wetland = seen(["wetland"])
        if let weather {
            if weather.isRaining { result.insert(.rain) }
            if weather.isSnowing { result.insert(.snow) }
            result.insert(weather.isRaining || weather.precipitationLast24h >= 1 || wetland ? .wet : .dry)

            let softGround = result.contains(.forest) || wetland || seen(["dirt_road", "trail", "path"])
            if result.contains(.wet), weather.precipitationLast24h >= 3, softGround,
               !result.contains(.sand), !result.contains(.snow) {
                result.insert(.mud)
            }
        } else if wetland {
            result.insert(.wet)
        }

        return result
    }
}
