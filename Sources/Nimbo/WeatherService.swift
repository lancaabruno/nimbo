import Foundation
import NimboCore
import Observation

@MainActor @Observable
final class WeatherService {
    static let city = "Campinas"
    static let region = "São Paulo"
    // Campinas, SP, resolved using Open-Meteo Geocoding (GeoNames ID 3467865).
    static let endpoint = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=-22.90556&longitude=-47.06083&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m&hourly=temperature_2m,weather_code,precipitation_probability,is_day&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=America%2FSao_Paulo&timeformat=unixtime&forecast_days=2")!

    private(set) var forecast: WeatherForecast?
    private(set) var updatedAt: Date?
    private(set) var isLoading = false
    private(set) var error: String?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    private let cacheKey = "weather.campinas.v1"

    init() {
        if let cached = UserDefaults.standard.data(forKey: cacheKey) {
            forecast = try? JSONDecoder().decode(WeatherForecast.self, from: cached)
            if forecast != nil { updatedAt = UserDefaults.standard.object(forKey: cacheKey + ".date") as? Date }
        }
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(20 * 60))
            }
        }
    }

    func refresh(force: Bool = false) async {
        guard !isLoading else { return }
        guard force || updatedAt.map({ Date().timeIntervalSince($0) >= 20 * 60 }) ?? true else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            var request = URLRequest(url: Self.endpoint)
            request.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let result = try JSONDecoder().decode(WeatherForecast.self, from: data)
            try Task.checkCancellation()
            forecast = result
            updatedAt = Date()
            error = nil
            UserDefaults.standard.set(data, forKey: cacheKey)
            UserDefaults.standard.set(updatedAt, forKey: cacheKey + ".date")
        } catch is CancellationError {
            return
        } catch {
            self.error = forecast == nil ? L10n.t("Sem conexão com o clima. Tente novamente.", "Can't reach the weather service. Try again.") : L10n.t("Sem conexão. Exibindo a última previsão.", "Offline. Showing the last forecast.")
        }
    }

    func stop() { refreshTask?.cancel() }
}
