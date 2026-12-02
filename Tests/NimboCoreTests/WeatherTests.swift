import Foundation
import Testing
@testable import NimboCore

struct WeatherTests {
    @Test func decodesOpenMeteoAndFiltersPastHours() throws {
        let json = #"""
        {"current":{"time":1796246100,"temperature_2m":24.7,"apparent_temperature":28.2,
         "relative_humidity_2m":81,"weather_code":2,"is_day":1,"wind_speed_10m":7.2},
         "daily":{"temperature_2m_max":[26.5],"temperature_2m_min":[20.7],"precipitation_probability_max":[93]},
         "hourly":{"time":[1000,2000,3000],"temperature_2m":[24,25,26],"weather_code":[2,3,61],
         "precipitation_probability":[10,20,80],"is_day":[1,1,0]}}
        """#
        let forecast = try JSONDecoder().decode(WeatherForecast.self, from: Data(json.utf8))
        #expect(forecast.current.temperature_2m == 24.7)
        let hours = forecast.nextHours(after: Date(timeIntervalSince1970: 1500))
        #expect(hours.count == 2)
        #expect(hours.first?.temperature == 25)
        #expect(hours.last?.rainProbability == 80)
    }

    @Test func conditionsDistinguishNightAndHandleUnknownCodes() {
        #expect(WeatherCondition(code: 0, isDay: false).symbol == "moon.stars.fill")
        #expect(WeatherCondition(code: 95, isDay: true).label == "Trovoadas")
        #expect(WeatherCondition(code: -1, isDay: true).label == "Condição indisponível")
    }

    @Test func mismatchedHourlyArraysDoNotCrash() throws {
        let json = #"""
        {"current":{"time":1000,"temperature_2m":24,"apparent_temperature":24,
         "relative_humidity_2m":80,"weather_code":0,"is_day":1,"wind_speed_10m":7},
         "daily":{"temperature_2m_max":[],"temperature_2m_min":[],"precipitation_probability_max":[]},
         "hourly":{"time":[1000,2000],"temperature_2m":[24],"weather_code":[0,0],
         "precipitation_probability":[],"is_day":[1,1]}}
        """#
        let forecast = try JSONDecoder().decode(WeatherForecast.self, from: Data(json.utf8))
        #expect(forecast.nextHours(after: Date(timeIntervalSince1970: 0)).isEmpty)
    }
}
