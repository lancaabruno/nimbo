import Foundation
import Testing
@testable import NimboMixer

@Suite("AppSetting: volume, mudo e curva de ganho")
struct AppSettingTests {
    @Test("Padrão é 100% sem mudo")
    func defaultValue() {
        let s = AppSetting()
        #expect(s.volume == 1)
        #expect(!s.muted)
        #expect(s.isDefault)
        #expect(s.gain == 1)
    }

    @Test("isDefault tolera arredondamento perto de 100%", arguments: [0.996, 1.0, 1.004] as [Float])
    func defaultTolerance(volume: Float) {
        #expect(AppSetting(volume: volume).isDefault)
    }

    @Test("Fora da tolerância não é padrão", arguments: [0.99, 1.01, 0, 3] as [Float])
    func notDefault(volume: Float) {
        #expect(!AppSetting(volume: volume).isDefault)
    }

    @Test("Mudo nunca é padrão, mesmo em 100%")
    func mutedIsNotDefault() {
        #expect(!AppSetting(volume: 1, muted: true).isDefault)
    }

    @Test("Mudo dá ganho zero em qualquer volume", arguments: [0, 0.5, 1, 2, 3] as [Float])
    func mutedGain(volume: Float) {
        #expect(AppSetting(volume: volume, muted: true).gain == 0)
    }

    @Test("Abaixo de 100% a curva é v^1,5 (50% ≈ −9 dB)")
    func perceptualCurve() {
        #expect(AppSetting(volume: 0).gain == 0)
        #expect(abs(AppSetting(volume: 0.5).gain - 0.353_553) < 0.000_01)
        #expect(abs(AppSetting(volume: 0.25).gain - 0.125) < 0.000_01)
        let db = 20 * log10(AppSetting(volume: 0.5).gain)
        #expect(abs(db - -9.03) < 0.05)
    }

    @Test("Acima de 100% o ganho é linear", arguments: [1, 1.5, 2] as [Float])
    func linearBoost(volume: Float) {
        #expect(AppSetting(volume: volume).gain == volume)
    }

    @Test("A curva é contínua e crescente de 0 a 200%")
    func monotonic() {
        var previous: Float = -1
        for step in 0...200 {
            let gain = AppSetting(volume: Float(step) / 100).gain
            #expect(gain > previous)
            previous = gain
        }
    }

    @Test("Volume máximo é 200%")
    func maxVolume() {
        #expect(AppSetting.maxVolume == 2)
    }

    @Test("Ajuste acima do teto (versões com 300%) cai para 200%; o resto fica igual")
    func clamped() {
        #expect(AppSetting(volume: 2.8, muted: true).clamped() == AppSetting(volume: 2, muted: true))
        #expect(AppSetting(volume: 0.4).clamped() == AppSetting(volume: 0.4))
        #expect(AppSetting(volume: -1).clamped() == AppSetting(volume: 0))
    }

    @Test("Codable: ida e volta preserva os valores")
    func roundTrip() throws {
        let original = ["com.spotify.client": AppSetting(volume: 0.42, muted: true)]
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode([String: AppSetting].self, from: data)
        #expect(decoded == original)
    }

    @Test("Lê o formato salvo pelas versões anteriores")
    func decodesStoredFormat() throws {
        let json = #"{"com.spotify.client":{"volume":0.5,"muted":false}}"#
        let decoded = try JSONDecoder().decode([String: AppSetting].self, from: Data(json.utf8))
        #expect(decoded["com.spotify.client"] == AppSetting(volume: 0.5, muted: false))
    }
}
