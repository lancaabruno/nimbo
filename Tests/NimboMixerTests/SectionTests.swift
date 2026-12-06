import Foundation
import Testing
@testable import NimboMixer

@MainActor
@Suite("Seções: principal e Sem áudio agora")
struct SectionTests {
    @Test("Tocando, ajustado e com microfone aberto vão para a seção principal; parado em 100% vai para Sem áudio agora")
    func classification() {
        let h = Harness(savedSettings: ["ajustado": AppSetting(volume: 0.5)])
        h.source.send([
            app("tocando", "Tocando", playing: true),
            app("ajustado", "Ajustado"),
            app("mic", "Mic", mic: true),
            app("parado", "Parado"),
        ])
        #expect(Set(h.model.mainApps.map(\.id)) == ["tocando", "ajustado", "mic"])
        #expect(h.model.idleApps.map(\.id) == ["parado"])
        #expect(h.model.apps.count == 4)
    }

    @Test("Com o popover aberto, app que começa a tocar sobe na hora para o fim da principal")
    func playingAppIsPromotedWhileOpen() {
        let h = Harness()
        h.source.send([app("a", "Alfa"), app("s", "Spotify", playing: true), app("z", "Zoom", playing: true)])
        h.model.setPanelVisible(true)
        #expect(h.model.mainApps.map(\.id) == ["s", "z"])
        #expect(h.model.idleApps.map(\.id) == ["a"])
        h.source.send([app("a", "Alfa", playing: true), app("s", "Spotify", playing: true), app("z", "Zoom", playing: true)])
        // As linhas que já estavam não mudam de lugar; o novo entra no fim.
        #expect(h.model.mainApps.map(\.id) == ["s", "z", "a"])
        #expect(h.model.idleApps.isEmpty)
    }

    @Test("Com o popover aberto, app que abre o microfone também sobe")
    func micAppIsPromotedWhileOpen() {
        let h = Harness()
        h.source.send([app("w", "WhatsApp")])
        h.model.setPanelVisible(true)
        h.source.send([app("w", "WhatsApp", mic: true)])
        #expect(h.model.mainApps.map(\.id) == ["w"])
    }

    @Test("Com o popover aberto, app que para de tocar continua na principal até reabrir")
    func stoppedAppStaysWhileOpen() {
        let h = Harness()
        h.source.send([app("s", "Spotify", playing: true), app("a", "Alfa")])
        h.model.setPanelVisible(true)
        h.source.send([app("s", "Spotify"), app("a", "Alfa")])
        #expect(h.model.mainApps.map(\.id) == ["s"])
        h.model.setPanelVisible(false)
        h.model.setPanelVisible(true)
        #expect(h.model.mainApps.isEmpty)
        #expect(h.model.idleApps.map(\.id) == ["a", "s"])
    }

    @Test("Mexer no volume de um app parado não o tira do lugar enquanto o popover está aberto")
    func adjustingIdleAppDoesNotMoveIt() {
        let h = Harness()
        let alfa = app("a", "Alfa")
        h.source.send([alfa, app("s", "Spotify", playing: true)])
        h.model.setPanelVisible(true)
        h.model.setVolume(0.5, for: alfa)
        h.source.send([alfa, app("s", "Spotify", playing: false)])
        #expect(h.model.idleApps.map(\.id) == ["a"])
        h.model.setPanelVisible(false)
        h.model.setPanelVisible(true)
        // Ao reabrir, o ajustado vai para a principal e o que parou desce.
        #expect(h.model.mainApps.map(\.id) == ["a"])
        #expect(h.model.idleApps.map(\.id) == ["s"])
    }

    @Test("Seção Sem áudio agora começa recolhida e lembra o estado")
    func idleCollapsedByDefault() {
        let h = Harness()
        #expect(!h.model.showIdleApps)
        h.model.setShowIdleApps(true)
        #expect(h.model.showIdleApps)
        #expect(h.defaults.bool(forKey: MixerModel.showIdleKey))
        let reopened = Harness { $0.defaults.set(true, forKey: MixerModel.showIdleKey) }
        #expect(reopened.model.showIdleApps)
    }

    @Test("Teclado só percorre a seção Sem áudio agora quando ela está aberta")
    func keyboardOrder() {
        let h = Harness()
        h.source.send([app("s", "Spotify", playing: true), app("a", "Alfa")])
        #expect(h.model.keyboardOrder == ["s"])
        h.model.setShowIdleApps(true)
        #expect(h.model.keyboardOrder == ["s", "a"])
    }

    @Test("Textos das seções", arguments: [(0, "Sem áudio agora (0)"), (3, "Sem áudio agora (3)")])
    func idleTitle(count: Int, title: String) {
        #expect(RowPresentation.idleSectionTitle(count: count) == title)
    }
}

@MainActor
@Suite("Fixar no topo")
struct PinTests {
    @Test("App fixado fica na seção principal, no topo, mesmo parado")
    func pinnedOnTop() {
        let h = Harness { $0.defaults.set(["music"], forKey: MixerModel.pinnedKey) }
        h.source.send([app("s", "Spotify", playing: true), app("music", "Music")])
        #expect(h.model.mainApps.map(\.id) == ["music", "s"])
        #expect(h.model.idleApps.isEmpty)
    }

    @Test("Vários fixados ficam em ordem alfabética entre si")
    func pinnedSorted() {
        let h = Harness { $0.defaults.set(["z", "b"], forKey: MixerModel.pinnedKey) }
        h.source.send([app("z", "Zoom"), app("b", "Brave"), app("s", "Spotify", playing: true)])
        #expect(h.model.mainApps.map(\.id) == ["b", "z", "s"])
    }

    @Test("Fixar com o popover aberto leva o app ao topo na hora e grava")
    func pinWhileOpen() {
        let h = Harness()
        let music = app("music", "Music")
        h.source.send([app("s", "Spotify", playing: true), music])
        h.model.setPanelVisible(true)
        h.model.togglePin(music)
        #expect(h.model.isPinned(music))
        #expect(h.model.mainApps.map(\.id) == ["music", "s"])
        #expect(h.model.idleApps.isEmpty)
        #expect(h.defaults.stringArray(forKey: MixerModel.pinnedKey) == ["music"])
    }

    @Test("Desafixar tira o destaque; o app só muda de seção ao reabrir")
    func unpin() {
        let h = Harness { $0.defaults.set(["music"], forKey: MixerModel.pinnedKey) }
        let music = app("music", "Music")
        h.source.send([app("s", "Spotify", playing: true), music])
        h.model.setPanelVisible(true)
        h.model.togglePin(music)
        #expect(!h.model.isPinned(music))
        #expect(h.model.mainApps.map(\.id).contains("music"))
        #expect(h.defaults.stringArray(forKey: MixerModel.pinnedKey) == [])
        h.model.setPanelVisible(false)
        h.model.setPanelVisible(true)
        #expect(h.model.idleApps.map(\.id) == ["music"])
    }
}

@MainActor
@Suite("Ocultar")
struct HideTests {
    @Test("Ocultar tira o app das duas seções, grava e desafixa")
    func hide() {
        let h = Harness { $0.defaults.set(["claude"], forKey: MixerModel.pinnedKey) }
        let claude = app("claude", "Claude")
        h.source.send([claude, app("s", "Spotify", playing: true)])
        h.model.hide(claude)
        #expect(!h.model.apps.contains { $0.id == "claude" })
        #expect(h.model.hiddenApps == ["claude"])
        #expect(!h.model.isPinned(claude))
        #expect(h.defaults.stringArray(forKey: MixerModel.hiddenKey) == ["claude"])
        #expect(h.defaults.stringArray(forKey: MixerModel.pinnedKey) == [])
    }

    @Test("App oculto continua oculto mesmo tocando e depois de reiniciar")
    func staysHidden() {
        let h = Harness { $0.defaults.set(["claude"], forKey: MixerModel.hiddenKey) }
        h.source.send([app("claude", "Claude", playing: true)])
        #expect(h.model.apps.isEmpty)
    }

    @Test("O ajuste de um app oculto continua valendo")
    func hiddenKeepsAdjustment() {
        let h = Harness()
        let spotify = app("s", "Spotify", playing: true)
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.model.hide(spotify)
        h.source.send([app("s", "Spotify", playing: false)])
        #expect(h.model.taps["s"] != nil)
    }

    @Test("Mostrar apps ocultos devolve todos à lista")
    func unhideAll() {
        let h = Harness { $0.defaults.set(["a", "b"], forKey: MixerModel.hiddenKey) }
        h.source.send([app("a", "Alfa"), app("b", "Beta", playing: true)])
        #expect(h.model.apps.isEmpty)
        h.model.unhideAll()
        #expect(h.model.hiddenApps.isEmpty)
        #expect(Set(h.model.apps.map(\.id)) == ["a", "b"])
        #expect(h.defaults.stringArray(forKey: MixerModel.hiddenKey) == [])
    }

    @Test("Texto do menu mostra quantos apps estão ocultos", arguments: [
        (0, "Mostrar apps ocultos"), (1, "Mostrar apps ocultos (1 app)"), (5, "Mostrar apps ocultos (5 apps)"),
    ])
    func showHiddenTitle(count: Int, title: String) {
        #expect(RowPresentation.showHiddenTitle(count: count) == title)
    }
}
