import Foundation
import Testing
@testable import NimboMixer

/// Espera os blocos já enfileirados na fila principal rodarem.
@MainActor
func drainMainQueue() async {
    await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
    }
}

@MainActor
@Suite("MixerModel: permissão de Gravação de Áudio do Sistema")
struct PermissionTests {
    let spotify = app("com.spotify.client", "Spotify", playing: true)

    @Test("Com permissão, intercepta normalmente e não pede nada")
    func authorized() {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        #expect(h.model.permission == .authorized)
        #expect(h.model.taps[spotify.id] != nil)
        #expect(h.permission.requestCount == 0)
    }

    @Test("Sem resposta ainda: guarda o ajuste, não intercepta e mostra o pedido do sistema")
    func unknownRequests() {
        let h = Harness { $0.permission.current = .unknown }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        #expect(h.model.taps.isEmpty)
        #expect(h.permission.requestCount == 1)
        #expect(h.model.isRequestingPermission)
        #expect(h.persisted[spotify.id] == AppSetting(volume: 0.5))
        #expect(h.model.tapErrors.isEmpty)
    }

    @Test("Mexer de novo enquanto o pedido está aberto não pede duas vezes")
    func singleRequestInFlight() {
        let h = Harness { $0.permission.current = .unknown }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.model.setVolume(0.4, for: spotify)
        h.model.requestPermission()
        #expect(h.permission.requestCount == 1)
    }

    @Test("Ao permitir, os ajustes salvos passam a valer na hora")
    func grantedAppliesSettings() async throws {
        let h = Harness { $0.permission.current = .unknown }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.permission.answer(true)
        await drainMainQueue()
        #expect(h.model.permission == .authorized)
        #expect(!h.model.isRequestingPermission)
        let tap = try #require(h.tap(spotify.id))
        #expect(abs(tap.targetGain - AppSetting(volume: 0.5).gain) < 0.000_1)
    }

    @Test("Ao negar, nada é interceptado e o aviso de Ajustes aparece")
    func deniedAfterRequest() async {
        let h = Harness { $0.permission.current = .unknown }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.permission.answer(false)
        await drainMainQueue()
        #expect(h.model.permission == .denied)
        #expect(h.model.taps.isEmpty)
        #expect(PermissionBanner.Content.forStatus(h.model.permission)?.action == .openSettings)
    }

    @Test("Negada: não intercepta, não pede de novo e não mostra erro por app")
    func deniedDoesNothing() {
        let h = Harness { $0.permission.current = .denied }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        #expect(h.model.taps.isEmpty)
        #expect(h.permission.requestCount == 0)
        #expect(h.model.tapErrors.isEmpty)
        #expect(h.model.setting(for: spotify).volume == 0.5)
    }

    @Test("Apps em 100% e em chamada nunca disparam o pedido")
    func noRequestWithoutNeed() {
        let h = Harness(savedSettings: ["net.whatsapp.WhatsApp": AppSetting(volume: 0.3)]) {
            $0.permission.current = .unknown
        }
        h.source.send([spotify, app("net.whatsapp.WhatsApp", "WhatsApp", playing: true, mic: true)])
        #expect(h.permission.requestCount == 0)
    }

    @Test("Permissão retirada em Ajustes: ao abrir o popover os taps são desfeitos (o som volta direto)")
    func revokedTearsDown() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let tap = try #require(h.tap(spotify.id))
        h.permission.current = .denied
        h.model.setPanelVisible(true)
        #expect(h.model.permission == .denied)
        #expect(tap.isStopped)
        #expect(h.model.taps.isEmpty)
        #expect(h.persisted[spotify.id] == AppSetting(volume: 0.5))
    }

    @Test("Permissão concedida em Ajustes: ao abrir o popover os ajustes voltam a valer")
    func grantedInSettings() {
        let h = Harness { $0.permission.current = .denied }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.permission.current = .authorized
        h.model.setPanelVisible(true)
        #expect(h.model.permission == .authorized)
        #expect(h.model.taps[spotify.id] != nil)
    }

    @Test("Abrir Ajustes é repassado ao sistema")
    func opensSettings() {
        let h = Harness { $0.permission.current = .denied }
        h.model.openPermissionSettings()
        #expect(h.permission.openedSettings == 1)
    }

    @Test("Ajuste salvo de antes, com permissão pendente: pede ao abrir o app")
    func savedSettingAtLaunch() {
        let h = Harness(savedSettings: [spotify.id: AppSetting(volume: 0.5)]) { $0.permission.current = .unknown }
        h.source.send([spotify])
        #expect(h.permission.requestCount == 1)
        #expect(h.model.taps.isEmpty)
    }
}

@Suite("Aviso de permissão")
struct PermissionBannerTests {
    @Test("Com permissão não há aviso")
    func authorized() {
        #expect(PermissionBanner.Content.forStatus(.authorized) == nil)
    }

    @Test("Antes de responder: explica e oferece Permitir")
    func unknown() throws {
        let content = try #require(PermissionBanner.Content.forStatus(.unknown))
        #expect(content.action == .request)
        #expect(content.buttonTitle == "Permitir…")
        #expect(!content.isWarning)
        #expect(content.message.contains("Nenhum áudio é gravado nem sai do seu Mac"))
    }

    @Test("Negada: avisa e leva aos Ajustes")
    func denied() throws {
        let content = try #require(PermissionBanner.Content.forStatus(.denied))
        #expect(content.action == .openSettings)
        #expect(content.buttonTitle == "Abrir Ajustes")
        #expect(content.isWarning)
        #expect(content.message.contains("Seus ajustes ficam salvos"))
    }
}
