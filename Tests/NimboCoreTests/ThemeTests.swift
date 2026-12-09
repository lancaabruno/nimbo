import Foundation
import Testing
@testable import NimboCore

@Suite("Temas")
struct ThemeTests {
    private func freshDefaults() -> UserDefaults {
        let name = "ThemeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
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
    @Test("Texto preto é legível sobre todas as cores", arguments: AccentTheme.allCases)
    func blackTextContrast(theme: AccentTheme) {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let (r, g, b) = theme.rgb
        let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        #expect((luminance + 0.05) / 0.05 >= 4.5)
    }
}
