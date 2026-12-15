import Foundation
import Testing
@testable import NimboCore

@Suite("Temas")
struct ThemeTests {
    /// Suíte num caminho temporário: um nome comum deixaria um .plist vazio em
    /// ~/Library/Preferences a cada teste. A pasta fica no diretório temporário do sistema.
    private func freshDefaults() -> UserDefaults {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("ThemeTests-\(UUID().uuidString)").appendingPathComponent("defaults").path
        return UserDefaults(suiteName: path)!
    }

    @Test("Começa com menta e o Nimbo")
    func defaults() {
        let store = ThemeStore(defaults: freshDefaults())
        #expect(store.accent == .mint)
        #expect(store.pet == .nimbo)
    }

    @Test("Guarda o tema e o mascote escolhidos")
    func persists() {
        let defaults = freshDefaults()
        let store = ThemeStore(defaults: defaults)
        store.accent = .purple
        store.pet = .bittie
        let reloaded = ThemeStore(defaults: defaults)
        #expect(reloaded.accent == .purple)
        #expect(reloaded.pet == .bittie)
    }

    @Test("Valor desconhecido volta ao padrão")
    func unknownValue() {
        let defaults = freshDefaults()
        defaults.set("neon", forKey: ThemeStore.accentKey)
        defaults.set("dragon", forKey: ThemeStore.petKey)
        let store = ThemeStore(defaults: defaults)
        #expect(store.accent == .mint)
        #expect(store.pet == .nimbo)
    }

    /// Botões usam texto preto sobre a cor de destaque: contraste de pelo menos 4,5:1 (WCAG AA).
    @Test("Texto preto é legível sobre os atalhos e todo o espectro",
          arguments: AccentTheme.presets + stride(from: 0, to: 360, by: 5).map { AccentTheme(hue: Double($0) / 360) })
    func blackTextContrast(theme: AccentTheme) {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let (r, g, b) = theme.rgb
        let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        #expect((luminance + 0.05) / 0.05 >= 4.5)
    }

    @Test("Quem tinha uma das cinco cores continua com ela")
    func legacyName() {
        let defaults = freshDefaults()
        defaults.set("ocean", forKey: ThemeStore.accentKey)
        #expect(ThemeStore(defaults: defaults).accent == .ocean)
    }

    @Test("Guarda uma cor do espectro")
    func customHue() {
        let defaults = freshDefaults()
        let store = ThemeStore(defaults: defaults)
        store.accent = AccentTheme(hue: 0.123)
        #expect(ThemeStore(defaults: defaults).accent == AccentTheme(hue: 0.123))
        #expect(ThemeStore(defaults: defaults).accent.hue == 44.0 / 360)
    }

    @Test("Os atalhos têm as mesmas cores de antes")
    func presetsKeepColors() {
        let (r, g, b) = AccentTheme.ocean.rgb
        #expect(abs(r - 0.16) < 0.02 && abs(g - 0.56) < 0.02 && abs(b - 1.0) < 0.02)
        let mint = AccentTheme.mint.rgb
        #expect(abs(mint.r - 0.65) < 0.02 && abs(mint.g - 0.94) < 0.02 && abs(mint.b - 0.77) < 0.02)
    }
}
