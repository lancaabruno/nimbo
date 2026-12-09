import Foundation
import NimboCore
import Observation

@MainActor @Observable
final class WeatherService {
    /// Cidade escolhida em Ajustes → Clima; Campinas até a pessoa escolher outra.
    private(set) var location: WeatherLocation
    private(set) var forecast: WeatherForecast?
    private(set) var updatedAt: Date?
    private(set) var isLoading = false
    private(set) var error: String?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var fetchTask: Task<Void, Never>?
    private static let locationKey = "weather.location.v1"
    private static let cacheKey = "weather.forecast.v2"

    init() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "weather.campinas.v1") // cache da versão com cidade fixa
        location = defaults.data(forKey: Self.locationKey)
            .flatMap { try? JSONDecoder().decode(WeatherLocation.self, from: $0) } ?? .campinas
        // A previsão salva só vale para a cidade com que foi buscada.
        if defaults.integer(forKey: Self.cacheKey + ".location") == location.id,
           let cached = defaults.data(forKey: Self.cacheKey),
           let decoded = try? JSONDecoder().decode(WeatherForecast.self, from: cached) {
            forecast = decoded
            updatedAt = defaults.object(forKey: Self.cacheKey + ".date") as? Date
        }
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(20 * 60))
            }
        }
    }

    /// Troca a cidade, descarta a previsão da anterior e busca a nova na hora.
    func setLocation(_ newLocation: WeatherLocation) {
        guard newLocation != location else { return }
        location = newLocation
        if let data = try? JSONEncoder().encode(newLocation) {
            UserDefaults.standard.set(data, forKey: Self.locationKey)
        }
        fetchTask?.cancel()
        fetchTask = nil
        isLoading = false
        forecast = nil
        updatedAt = nil
        error = nil
        Task { await refresh(force: true) }
    }

    func refresh(force: Bool = false) async {
        guard !isLoading else { return }
        guard force || updatedAt.map({ Date().timeIntervalSince($0) >= 20 * 60 }) ?? true else { return }
        let task = Task { await fetch(for: location) }
        fetchTask = task
        await task.value
    }

    private func fetch(for requested: WeatherLocation) async {
        isLoading = true
        defer { if location == requested { isLoading = false } }
        do {
            var request = URLRequest(url: requested.forecastURL)
            request.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let result = try JSONDecoder().decode(WeatherForecast.self, from: data)
            try Task.checkCancellation()
            guard location == requested else { return }
            forecast = result
            updatedAt = Date()
            error = nil
            let defaults = UserDefaults.standard
            defaults.set(data, forKey: Self.cacheKey)
            defaults.set(updatedAt, forKey: Self.cacheKey + ".date")
            defaults.set(requested.id, forKey: Self.cacheKey + ".location")
        } catch {
            guard !Task.isCancelled, !(error is CancellationError), location == requested else { return }
            self.error = forecast == nil ? L10n.t("Sem conexão com o clima. Tente novamente.", "Can't reach the weather service. Try again.") : L10n.t("Sem conexão. Exibindo a última previsão.", "Offline. Showing the last forecast.")
        }
    }

    /// Cidades com esse nome, no idioma do Nimbo. Lança erro se a busca falhar.
    func searchLocations(_ query: String) async throws -> [WeatherLocation] {
        guard let url = WeatherLocation.searchURL(for: query, language: L10n.current.rawValue) else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try WeatherLocation.decodeSearch(data)
    }

    func stop() {
        refreshTask?.cancel()
        fetchTask?.cancel()
    }
}
