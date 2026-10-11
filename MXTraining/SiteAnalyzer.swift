import CoreLocation
import OSLog
import UIKit
import Vision

struct SiteAnalysis {
    var placeName: String?
    var latitude: Double?
    var longitude: Double?
    var weather: WeatherInfo?
    var conditions: Set<Condition>
}

/// Reads the place: location → place name and weather, photo → terrain and light.
/// Every part is optional – without network, location or photo the result is just less detailed.
private let logger = Logger(subsystem: "se.ladenfors.mxtraining", category: "analysis")

enum SiteAnalyzer {
    @MainActor
    static func analyze(image: UIImage?, date: Date = .now) async -> SiteAnalysis {
        async let imageResult = classify(image)
        let location = await LocationProvider().currentLocation()
        async let place = placeName(for: location)
        async let weather = fetchWeather(for: location)

        let (labels, brightness) = await imageResult
        let currentWeather = await weather
        let topLabels = labels.sorted { $0.value > $1.value }.prefix(10)
            .map { "\($0.key)=\(String(format: "%.2f", $0.value))" }.joined(separator: " ")
        logger.info("Photo: \(topLabels, privacy: .public) brightness=\(brightness ?? -1, privacy: .public)")
        return SiteAnalysis(
            placeName: await place,
            latitude: location?.coordinate.latitude,
            longitude: location?.coordinate.longitude,
            weather: currentWeather,
            conditions: ConditionInference.conditions(
                labels: labels,
                weather: currentWeather,
                brightness: brightness,
                date: date
            )
        )
    }

    // MARK: - Photo

    static func classify(_ image: UIImage?) async -> (labels: [String: Float], brightness: Double?) {
        guard let cgImage = image?.cgImage else { return ([:], nil) }
        return await Task.detached(priority: .userInitiated) {
            var labels: [String: Float] = [:]
            let request = VNClassifyImageRequest()
            do {
                try VNImageRequestHandler(cgImage: cgImage, orientation: .up).perform([request])
                for observation in request.results ?? [] where observation.confidence > 0.05 {
                    labels[observation.identifier] = observation.confidence
                }
            } catch {
                logger.error("Photo analysis failed: \(error, privacy: .public)")
            }
            return (labels, averageBrightness(cgImage))
        }.value
    }

    private static func averageBrightness(_ image: CGImage) -> Double? {
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side,
                bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        var total = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            total += 0.2126 * Double(pixels[i]) + 0.7152 * Double(pixels[i + 1]) + 0.0722 * Double(pixels[i + 2])
        }
        return total / Double(side * side) / 255
    }

    // MARK: - Place and weather

    static func placeName(for location: CLLocation?) async -> String? {
        guard let location else { return nil }
        let placemark = try? await CLGeocoder()
            .reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "sv_SE"))
            .first
        return placemark?.subLocality ?? placemark?.locality ?? placemark?.name
    }

    /// Weather from Open-Meteo (free, no key). The location is rounded to about 1 km.
    static func fetchWeather(for location: CLLocation?) async -> WeatherInfo? {
        guard let coordinate = location?.coordinate else { return nil }
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.2f", coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.2f", coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,precipitation,weather_code,is_day"),
            URLQueryItem(name: "hourly", value: "precipitation"),
            URLQueryItem(name: "past_hours", value: "24"),
            URLQueryItem(name: "forecast_hours", value: "1"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
            return WeatherInfo(
                temperature: response.current.temperature2m,
                precipitationLast24h: response.hourly.precipitation.compactMap { $0 }.reduce(0, +),
                currentPrecipitation: response.current.precipitation,
                weatherCode: response.current.weatherCode,
                isDay: response.current.isDay == 1
            )
        } catch {
            print("Couldn't fetch the weather: \(error)")
            return nil
        }
    }

    private struct OpenMeteoResponse: Decodable {
        struct Current: Decodable {
            let temperature2m: Double
            let precipitation: Double
            let weatherCode: Int
            let isDay: Int

            enum CodingKeys: String, CodingKey {
                case temperature2m = "temperature_2m"
                case precipitation
                case weatherCode = "weather_code"
                case isDay = "is_day"
            }
        }

        struct Hourly: Decodable {
            let precipitation: [Double?]
        }

        let current: Current
        let hourly: Hourly
    }
}

/// Fetches a location once (asks for permission if needed).
@MainActor
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation?, Never>?

    func currentLocation(timeout: Duration = .seconds(12)) async -> CLLocation? {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            manager.delegate = self
            manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            switch manager.authorizationStatus {
            case .notDetermined:
                manager.requestWhenInUseAuthorization()
            case .authorizedWhenInUse, .authorizedAlways:
                manager.requestLocation()
            default:
                finish(nil)
            }
            Task {
                try? await Task.sleep(for: timeout)
                self.finish(self.manager.location)
            }
        }
    }

    private func finish(_ location: CLLocation?) {
        continuation?.resume(returning: location)
        continuation = nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch self.manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways:
                self.manager.requestLocation()
            case .denied, .restricted:
                self.finish(nil)
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let location = locations.last
        Task { @MainActor in self.finish(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(self.manager.location) }
    }
}
