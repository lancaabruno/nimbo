import Foundation

public struct WeatherForecast: Codable, Sendable {
    public struct Current: Codable, Sendable {
        public let time: Double
        public let temperature_2m: Double
        public let apparent_temperature: Double
        public let relative_humidity_2m: Double
        public let weather_code: Int
        public let is_day: Int
        public let wind_speed_10m: Double
    }
    public struct Daily: Codable, Sendable {
        public let temperature_2m_max: [Double]
        public let temperature_2m_min: [Double]
        public let precipitation_probability_max: [Double]
    }
    public struct Hourly: Codable, Sendable {
        public let time: [Double]
        public let temperature_2m: [Double]
        public let weather_code: [Int]
        public let precipitation_probability: [Double]
        public let is_day: [Int]
    }
    public struct Hour: Identifiable, Sendable {
        public var id: Double { time.timeIntervalSince1970 }
        public let time: Date
        public let temperature: Double
        public let condition: WeatherCondition
        public let rainProbability: Double
    }
    public let current: Current
    public let daily: Daily
    public let hourly: Hourly

    public var condition: WeatherCondition { WeatherCondition(code: current.weather_code, isDay: current.is_day == 1) }

    /// Refuses malformed parallel arrays instead of indexing untrusted API data.
    public func nextHours(after now: Date, limit: Int = 5) -> [Hour] {
        let count = [hourly.time.count, hourly.temperature_2m.count, hourly.weather_code.count,
                     hourly.precipitation_probability.count, hourly.is_day.count].min() ?? 0
        return (0..<count).filter { hourly.time[$0] >= now.timeIntervalSince1970 }.prefix(max(0, limit)).map {
            Hour(time: Date(timeIntervalSince1970: hourly.time[$0]), temperature: hourly.temperature_2m[$0],
                 condition: WeatherCondition(code: hourly.weather_code[$0], isDay: hourly.is_day[$0] == 1),
                 rainProbability: hourly.precipitation_probability[$0])
        }
    }
}

public struct WeatherCondition: Sendable, Equatable {
    public let label: String
    public let symbol: String
    public init(code: Int, isDay: Bool) {
        switch code {
        case 0: (label, symbol) = (isDay ? L10n.t("Céu limpo", "Clear sky") : L10n.t("Noite limpa", "Clear night"), isDay ? "sun.max.fill" : "moon.stars.fill")
        case 1, 2: (label, symbol) = (L10n.t("Parcialmente nublado", "Partly cloudy"), isDay ? "cloud.sun.fill" : "cloud.moon.fill")
        case 3: (label, symbol) = (L10n.t("Nublado", "Cloudy"), "cloud.fill")
        case 45, 48: (label, symbol) = (L10n.t("Neblina", "Fog"), "cloud.fog.fill")
        case 51...57: (label, symbol) = (L10n.t("Garoa", "Drizzle"), "cloud.drizzle.fill")
        case 61...67, 80...82: (label, symbol) = (L10n.t("Chuva", "Rain"), "cloud.rain.fill")
        case 71...77, 85, 86: (label, symbol) = (L10n.t("Neve", "Snow"), "cloud.snow.fill")
        case 95...99: (label, symbol) = (L10n.t("Trovoadas", "Thunderstorms"), "cloud.bolt.rain.fill")
        default: (label, symbol) = (L10n.t("Condição indisponível", "Condition unavailable"), "cloud")
        }
    }
}
