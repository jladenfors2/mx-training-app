import Foundation

/// Conditions during a session – suggested from the photo, weather and time of day, but can be changed.
enum Condition: String, Codable, CaseIterable, Identifiable {
    case day, evening, dry, wet, rain, mud, sand, gravel, rocks, roots, forest, jumps, hills, water, snow, open

    var id: String { rawValue }

    var label: String {
        switch self {
        case .day: String(localized: "Day", comment: "Condition")
        case .evening: String(localized: "Evening", comment: "Condition")
        case .dry: String(localized: "Dry", comment: "Condition")
        case .wet: String(localized: "Wet", comment: "Condition")
        case .rain: String(localized: "Rain", comment: "Condition")
        case .mud: String(localized: "Mud", comment: "Condition")
        case .sand: String(localized: "Sand", comment: "Condition")
        case .gravel: String(localized: "Gravel", comment: "Condition")
        case .rocks: String(localized: "Rocks", comment: "Condition")
        case .roots: String(localized: "Roots", comment: "Condition")
        case .forest: String(localized: "Forest", comment: "Condition")
        case .jumps: String(localized: "Jumps", comment: "Condition")
        case .hills: String(localized: "Hills", comment: "Condition")
        case .water: String(localized: "Water", comment: "Condition")
        case .snow: String(localized: "Snow", comment: "Condition")
        case .open: String(localized: "Open ground", comment: "Condition")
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

    /// The condition that can't apply at the same time.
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
        self == .open ? String(localized: "open ground", comment: "Condition in a title") : label.lowercased(with: AppLanguage.locale)
    }

    /// Which conditions matter most to include in the title.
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
        return String(localized: "\(Int(temperature.rounded()))° · \(rain) mm of rain in the last 24 hours")
    }

    /// WMO weather codes for rain, drizzle and thunderstorms.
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

/// The place and conditions of a session.
struct SiteInfo: Codable, Hashable {
    var conditions: [Condition] = []
    var placeName: String?
    var latitude: Double?
    var longitude: Double?
    var weather: WeatherInfo?
    var photoFileName: String?
}

enum TitleBuilder {
    /// "Evening session at Täby · wet, mud, forest · 9 October"
    static func make(conditions: Set<Condition>, placeName: String?, date: Date) -> String {
        let evening = conditions.contains(.evening)
        let head: String
        if let place = placeName?.trimmed, !place.isEmpty {
            head = evening ? String(localized: "Evening session at \(place)") : String(localized: "Day session at \(place)")
        } else {
            head = evening ? String(localized: "Evening session") : String(localized: "Day session")
        }
        // "Rain" says nothing more about the ground than "wet" – make room for the terrain instead.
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
    /// Turns Apple Vision photo labels, weather and time of day into conditions.
    /// - Parameters:
    ///   - labels: Vision label → confidence (0–1).
    ///   - brightness: the photo's average brightness (0–1).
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

        // Day or evening
        let hour = calendar.component(.hour, from: date)
        let darkPhoto = (brightness ?? 1) < 0.18 || seen(["night_sky"])
        let evening = weather.map { !$0.isDay } == true || hour >= 18 || hour < 5 || darkPhoto
        result.insert(evening ? .evening : .day)

        // Terrain from the photo
        if seen(["sand", "sand_dune", "desert", "beach"], 0.25) { result.insert(.sand) }
        if seen(["forest", "jungle", "tree", "moss", "wood_natural"]) { result.insert(.forest) }
        if seen(["rocks", "cliff", "rock_climbing"]) { result.insert(.rocks) }
        if seen(["hill", "mountain"]) { result.insert(.hills) }
        if seen(["water_body", "river", "lake", "waterways", "waterfall"], 0.35) { result.insert(.water) }
        if seen(["snow"]) { result.insert(.snow) }
        if seen(["grass"]) && !result.contains(.forest) { result.insert(.open) }

        // Wet or dry – the weather is more reliable than the photo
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
