import Foundation
import Testing
@testable import NimboCore

struct WeatherLocationTests {
    @Test func decodesSearchResultsAndSkipsInvalidCoordinates() throws {
        let json = #"""
        {"results":[
          {"id":2988507,"name":"Paris","latitude":48.85341,"longitude":2.3488,"country_code":"FR",
           "admin1":"Île-de-France","country":"França","timezone":"Europe/Paris"},
          {"id":1,"name":"Nowhere","latitude":120,"longitude":0},
          {"id":4717560,"name":"Paris","latitude":33.66094,"longitude":-95.55551,"country_code":"US",
           "admin1":"Texas","country":"Estados Unidos"}
        ],"generationtime_ms":0.5}
        """#
        let results = try WeatherLocation.decodeSearch(Data(json.utf8))
        #expect(results.map(\.id) == [2988507, 4717560])
        #expect(results[0].detail == "Île-de-France, França")
        #expect(results[0].timeZone?.identifier == "Europe/Paris")
        #expect(results[1].timezone == nil)
    }

    @Test func emptySearchHasNoResultsKey() throws {
        #expect(try WeatherLocation.decodeSearch(Data(#"{"generationtime_ms":0.3}"#.utf8)).isEmpty)
    }

    @Test func searchNeedsTwoLettersAndEncodesTheName() throws {
        #expect(WeatherLocation.searchURL(for: " a ", language: "pt") == nil)
        let url = try #require(WeatherLocation.searchURL(for: "São Paulo", language: "pt"))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.host == "geocoding-api.open-meteo.com")
        #expect(items.first { $0.name == "name" }?.value == "São Paulo")
        #expect(items.first { $0.name == "language" }?.value == "pt")
    }

    @Test func forecastURLUsesCoordinatesAndTimezone() throws {
        let url = WeatherLocation.campinas.forecastURL
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first { $0.name == "latitude" }?.value == "-22.90556")
        #expect(items.first { $0.name == "timezone" }?.value == "America/Sao_Paulo")
        let noZone = WeatherLocation(id: 1, name: "X", region: nil, country: nil, countryCode: nil,
                                     latitude: 1, longitude: 2, timezone: nil)
        let zone = URLComponents(url: noZone.forecastURL, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "timezone" }?.value
        #expect(zone == "auto")
    }

    @Test func storedLocationRoundTrips() throws {
        let data = try JSONEncoder().encode(WeatherLocation.campinas)
        #expect(try JSONDecoder().decode(WeatherLocation.self, from: data) == .campinas)
        #expect(WeatherLocation.campinas.detail == "São Paulo")
    }
}
