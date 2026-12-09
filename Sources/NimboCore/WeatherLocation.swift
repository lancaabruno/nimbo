import Foundation

/// Cidade usada pelo clima, escolhida nos Ajustes pela busca do Open-Meteo Geocoding.
public struct WeatherLocation: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: Int
    public let name: String
    /// Estado ou província (`admin1` no Open-Meteo).
    public let region: String?
    public let country: String?
    public let countryCode: String?
    public let latitude: Double
    public let longitude: Double
    /// Fuso IANA da cidade; sem ele a previsão usa `timezone=auto`.
    public let timezone: String?

    public init(id: Int, name: String, region: String?, country: String?, countryCode: String?,
                latitude: Double, longitude: Double, timezone: String?) {
        self.id = id
        self.name = name
        self.region = region
        self.country = country
        self.countryCode = countryCode
        self.latitude = latitude
        self.longitude = longitude
        self.timezone = timezone
    }

    /// Campinas, SP (GeoNames 3467865): o local padrão até a pessoa escolher outro.
    public static let campinas = WeatherLocation(
        id: 3467865, name: "Campinas", region: "São Paulo", country: nil, countryCode: "BR",
        latitude: -22.90556, longitude: -47.06083, timezone: "America/Sao_Paulo")

    /// Linha de detalhe: estado e país, sem repetir o nome da cidade.
    public var detail: String {
        [region, country].compactMap { $0 }.filter { !$0.isEmpty && $0 != name }.joined(separator: ", ")
    }

    public var timeZone: TimeZone? { timezone.flatMap(TimeZone.init(identifier:)) }

    public var forecastURL: URL {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability,is_day"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "timezone", value: timezone ?? "auto"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "forecast_days", value: "2"),
        ]
        return components.url!
    }

    /// Busca de cidades por nome; `nil` para textos curtos demais (a API pede ao menos 2 letras).
    public static func searchURL(for query: String, language: String) -> URL? {
        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.count >= 2 else { return nil }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "format", value: "json"),
        ]
        return components.url
    }

    /// Resultados da busca; sem `results` quando nada foi encontrado.
    public static func decodeSearch(_ data: Data) throws -> [WeatherLocation] {
        struct Response: Decodable {
            struct Result: Decodable {
                let id: Int
                let name: String
                let latitude: Double
                let longitude: Double
                let admin1: String?
                let country: String?
                let country_code: String?
                let timezone: String?
            }
            let results: [Result]?
        }
        return try JSONDecoder().decode(Response.self, from: data).results?.compactMap {
            guard $0.latitude.isFinite, $0.longitude.isFinite,
                  (-90...90).contains($0.latitude), (-180...180).contains($0.longitude) else { return nil }
            return WeatherLocation(id: $0.id, name: $0.name, region: $0.admin1, country: $0.country,
                                   countryCode: $0.country_code, latitude: $0.latitude,
                                   longitude: $0.longitude, timezone: $0.timezone)
        } ?? []
    }
}
