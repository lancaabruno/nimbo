import CoreAudio
import Foundation
import Testing
@testable import NimboMixer

@MainActor
@Suite("MixerModel: lista de apps")
struct AppListTests {
    @Test("Mostra apps normais mesmo parados; oculta agentes parados")
    func filtering() {
        let h = Harness()
        h.source.send([
            app("com.apple.Safari", "Safari"),
            app("com.apple.controlcenter", "Control Center", regular: false),
            app("com.raycast.macos", "Raycast", playing: true, regular: false),
        ])
        #expect(h.model.apps.map(\.id) == ["com.raycast.macos", "com.apple.Safari"])
    }

    @Test("Agente parado com ajuste salvo continua na lista")
    func agentWithSetting() {
        let h = Harness(savedSettings: ["com.logi.agent": AppSetting(volume: 0.5)])
        h.source.send([app("com.logi.agent", "Logi", regular: false)])
        #expect(h.model.apps.map(\.id) == ["com.logi.agent"])
    }

    @Test("Com o popover fechado: tocando primeiro, depois ordem alfabética sem diferenciar maiúsculas")
    func sorting() {
        let h = Harness()
        h.source.send([
            app("b", "beta"), app("z", "Zoom", playing: true), app("a", "Alfa"), app("s", "spotify", playing: true),
        ])
        #expect(h.model.apps.map(\.name) == ["spotify", "Zoom", "Alfa", "beta"])
    }

    @Test("Com o popover aberto as linhas não mudam de lugar quando um app para ou começa a tocar")
    func stableWhileOpen() {
        let h = Harness()
        h.source.send([app("a", "Alfa"), app("s", "Spotify", playing: true)])
        h.model.setPanelVisible(true)
        #expect(h.model.apps.map(\.id) == ["s", "a"])

        h.source.send([app("a", "Alfa", playing: true), app("s", "Spotify")])
        #expect(h.model.apps.map(\.id) == ["s", "a"])
        // O estado de cada app é atualizado mesmo sem reordenar.
        #expect(h.model.apps.first { $0.id == "a" }?.isPlaying == true)
    }

    @Test("Com o popover aberto, app novo entra na seção certa e app que fechou sai")
    func appendAndRemoveWhileOpen() {
        let h = Harness()
        h.source.send([app("b", "Beta"), app("c", "Charlie")])
        h.model.setPanelVisible(true)
        h.source.send([app("a", "Alfa", playing: true), app("c", "Charlie")])
        #expect(h.model.mainApps.map(\.id) == ["a"])
        #expect(h.model.idleApps.map(\.id) == ["c"])
    }

    @Test("Apps novos entram no fim da seção, ordenados entre si")
    func freshAppsSorted() {
        let h = Harness()
        h.source.send([app("c", "Charlie")])
        h.model.setPanelVisible(true)
        h.source.send([app("c", "Charlie"), app("y", "Yankee"), app("x", "Xray"), app("b", "Bravo", playing: true)])
        #expect(h.model.mainApps.map(\.id) == ["b"])
        #expect(h.model.idleApps.map(\.id) == ["c", "x", "y"])
    }

    @Test("Reabrir o popover reordena")
    func resortsOnReopen() {
        let h = Harness()
        h.source.send([app("a", "Alfa"), app("s", "Spotify", playing: true)])
        h.model.setPanelVisible(true)
        h.source.send([app("a", "Alfa", playing: true), app("s", "Spotify")])
        h.model.setPanelVisible(false)
        h.model.setPanelVisible(true)
        #expect(h.model.apps.map(\.id) == ["a", "s"])
    }

    @Test("Lista vazia")
    func empty() {
        let h = Harness()
        h.source.send([])
        #expect(h.model.apps.isEmpty)
        #expect(h.source.started)
    }
}

@MainActor
@Suite("MixerModel: interceptação (taps)")
struct TapLifecycleTests {
    let spotify = app("com.spotify.client", "Spotify", playing: true, ids: [11, 12])

    @Test("App em 100% não é interceptado")
    func defaultNotTapped() {
        let h = Harness()
        h.source.send([spotify])
        #expect(h.taps.created.isEmpty)
        #expect(h.model.taps.isEmpty)
    }

    @Test("Baixar o volume cria o tap na saída atual com os processos do app e o ganho certo")
    func createsTap() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let tap = try #require(h.tap(spotify.id))
        #expect(tap.processObjectIDs == [11, 12])
        #expect(tap.outputDeviceID == 50)
        #expect(abs(tap.targetGain - AppSetting(volume: 0.5).gain) < 0.000_1)
        #expect(h.persisted[spotify.id] == AppSetting(volume: 0.5))
    }

    @Test("Mudar o volume de novo só atualiza o ganho, sem recriar o tap")
    func updatesGainInPlace() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.model.setVolume(2, for: spotify)
        #expect(h.taps.created.count == 1)
        #expect(try #require(h.tap(spotify.id)).targetGain == 2)
    }

    @Test("Voltar para 100% desfaz o tap só depois do atraso")
    func releaseAfterDelay() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let tap = try #require(h.tap(spotify.id))
        h.model.setVolume(1, for: spotify)
        #expect(tap.targetGain == 1)
        #expect(!tap.isStopped)
        #expect(h.scheduler.scheduled.last?.delay == MixerModel.releaseDelay)
        #expect(h.persisted[spotify.id] == nil)

        h.scheduler.runAll()
        #expect(tap.isStopped)
        #expect(h.model.taps[spotify.id] == nil)
    }

    @Test("Passar pelo 100% e sair dele antes do atraso mantém o mesmo tap")
    func passingThroughHundred() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.model.setVolume(1, for: spotify)
        h.model.setVolume(1.2, for: spotify)
        h.scheduler.runAll()
        #expect(h.taps.created.count == 1)
        try #expect(!(try #require(h.tap(spotify.id))).isStopped)
    }

    @Test("Mudo cria o tap com ganho zero; desmutar em 100% libera o tap")
    func muteAndUnmute() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.toggleMute(for: spotify)
        #expect(try #require(h.tap(spotify.id)).targetGain == 0)
        #expect(h.model.setting(for: spotify).muted)
        h.model.toggleMute(for: spotify)
        h.scheduler.runAll()
        #expect(h.model.taps[spotify.id] == nil)
    }

    @Test("Mudo guarda o nível: ao desmutar volta ao mesmo volume")
    func muteKeepsLevel() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.6, for: spotify)
        h.model.toggleMute(for: spotify)
        #expect(h.model.setting(for: spotify) == AppSetting(volume: 0.6, muted: true))
        h.model.toggleMute(for: spotify)
        #expect(abs(try #require(h.tap(spotify.id)).targetGain - AppSetting(volume: 0.6).gain) < 0.000_1)
    }

    @Test("Mexer no slider acima de 0 tira o mudo")
    func sliderUnmutes() {
        let h = Harness()
        h.source.send([spotify])
        h.model.toggleMute(for: spotify)
        h.model.setVolume(0.3, for: spotify)
        #expect(!h.model.setting(for: spotify).muted)
    }

    @Test("Levar o slider a 0 não muda o estado de mudo")
    func zeroKeepsMuteState() {
        let h = Harness()
        h.source.send([spotify])
        h.model.toggleMute(for: spotify)
        h.model.setVolume(0, for: spotify)
        #expect(h.model.setting(for: spotify).muted)

        h.model.reset(spotify)
        h.model.setVolume(0, for: spotify)
        #expect(!h.model.setting(for: spotify).muted)
        #expect(h.tap(spotify.id)?.targetGain == 0)
    }

    @Test("Volume fora da faixa é limitado a 0…200%")
    func clampsVolume() {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(9, for: spotify)
        #expect(h.model.setting(for: spotify).volume == 2)
        h.model.setVolume(-1, for: spotify)
        #expect(h.model.setting(for: spotify).volume == 0)
    }

    @Test("Reset volta para 100%, apaga o ajuste salvo e agenda a liberação")
    func reset() {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.4, for: spotify)
        h.model.reset(spotify)
        #expect(h.model.setting(for: spotify) == AppSetting())
        #expect(h.persisted.isEmpty)
        h.scheduler.runAll()
        #expect(h.model.taps.isEmpty)
    }

    @Test("Ajuste salvo é aplicado quando o app aparece")
    func appliesSavedSetting() throws {
        let h = Harness(savedSettings: [spotify.id: AppSetting(volume: 0.3)])
        #expect(h.taps.created.isEmpty)
        h.source.send([spotify])
        try #expect(abs(try #require(h.tap(spotify.id)).targetGain - AppSetting(volume: 0.3).gain) < 0.000_1)
    }

    @Test("App que fechou tem o tap desfeito")
    func appQuits() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let tap = try #require(h.tap(spotify.id))
        h.source.send([])
        #expect(tap.isStopped)
        #expect(h.model.taps.isEmpty)
        // O ajuste continua salvo para quando o app voltar.
        #expect(h.persisted[spotify.id] == AppSetting(volume: 0.5))
    }

    @Test("Novo processo do app (ex.: aba nova) atualiza o tap no lugar, sem recriar")
    func processListChangesInPlace() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let tap = try #require(h.tap(spotify.id))
        h.source.send([app("com.spotify.client", "Spotify", playing: true, ids: [11, 12, 13])])
        #expect(h.taps.created.count == 1)
        #expect(!tap.isStopped)
        #expect(tap.processObjectIDs == [11, 12, 13])
        #expect(h.tap(spotify.id) === tap)
    }

    @Test("Se não der para atualizar no lugar, o tap antigo vai a silêncio antes de criar o novo")
    func replaceSilencesOldFirst() throws {
        let h = Harness { $0.taps.updatesFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let old = try #require(h.tap(spotify.id))
        var oldGainAtCreation: Float?
        var oldStoppedAtCreation: Bool?
        h.taps.beforeMake = {
            oldGainAtCreation = old.targetGain
            oldStoppedAtCreation = old.isStopped
        }
        h.source.send([app("com.spotify.client", "Spotify", playing: true, ids: [11, 12, 13])])
        // O antigo continua mutando o app (não deixa tocar em 100%), mas sem som, enquanto o novo nasce.
        #expect(oldGainAtCreation == 0)
        #expect(oldStoppedAtCreation == false)
        #expect(old.isStopped)
        let new = try #require(h.tap(spotify.id))
        #expect(new !== old)
        #expect(new.processObjectIDs == [11, 12, 13])
        #expect(abs(new.targetGain - AppSetting(volume: 0.5).gain) < 0.000_1)
    }

    @Test("Se recriar também falhar, o tap antigo continua valendo e o erro aparece")
    func replaceFailsKeepsOld() throws {
        let h = Harness { $0.taps.updatesFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let old = try #require(h.tap(spotify.id))
        h.taps.shouldFail = true
        h.source.send([app("com.spotify.client", "Spotify", playing: true, ids: [11, 12, 13])])
        #expect(!old.isStopped)
        #expect(abs(old.targetGain - AppSetting(volume: 0.5).gain) < 0.000_1)
        #expect(h.tap(spotify.id) === old)
        #expect(h.model.tapErrors[spotify.id] != nil)
    }

    @Test("Tap esperando liberação em 100% que não atualiza é simplesmente desfeito")
    func pendingReleaseNotRecreated() throws {
        let h = Harness { $0.taps.updatesFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let old = try #require(h.tap(spotify.id))
        h.model.reset(spotify)
        h.source.send([app("com.spotify.client", "Spotify", playing: true, ids: [11, 12, 13])])
        #expect(old.isStopped)
        #expect(h.taps.created.count == 1)
        #expect(h.model.taps.isEmpty)
    }

    @Test("Trocar a saída recria todos os taps no dispositivo novo")
    func outputChange() throws {
        let h = Harness()
        let safari = app("com.apple.Safari", "Safari", playing: true, ids: [20])
        h.source.send([spotify, safari])
        h.model.setVolume(0.5, for: spotify)
        h.model.setVolume(0.7, for: safari)
        let oldTaps = h.taps.created
        h.output.switchTo(77, name: "AirPods", hasVolume: true)
        #expect(oldTaps.allSatisfy { $0.isStopped })
        #expect(try #require(h.tap(spotify.id)).outputDeviceID == 77)
        #expect(try #require(h.tap(safari.id)).outputDeviceID == 77)
        #expect(abs(try #require(h.tap(safari.id)).targetGain - AppSetting(volume: 0.7).gain) < 0.000_1)
        #expect(h.model.outputName == "AirPods")
    }

    @Test("Na troca de saída o tap novo nasce antes de o antigo ser desfeito")
    func outputChangeMakeBeforeBreak() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let old = try #require(h.tap(spotify.id))
        var oldStoppedAtCreation: Bool?
        h.taps.beforeMake = { oldStoppedAtCreation = old.isStopped }
        h.output.switchTo(77, name: "AirPods")
        #expect(oldStoppedAtCreation == false)
        #expect(old.isStopped)
        // Em outra saída não há som dobrado: o antigo não precisa ir a silêncio antes.
        #expect(old.targetGain == AppSetting(volume: 0.5).gain)
    }

    @Test("Falha ao recriar na saída nova: desfaz o antigo e mostra o erro")
    func outputChangeFails() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let old = try #require(h.tap(spotify.id))
        h.taps.shouldFail = true
        h.output.switchTo(77, name: "AirPods")
        #expect(old.isStopped)
        #expect(h.model.taps.isEmpty)
        #expect(h.model.tapErrors[spotify.id] != nil)
    }

    @Test("Tap esperando liberação em 100% não é recriado na saída nova")
    func outputChangeWithPendingRelease() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let old = try #require(h.tap(spotify.id))
        h.model.reset(spotify)
        h.output.switchTo(77, name: "AirPods")
        #expect(old.isStopped)
        #expect(h.taps.created.count == 1)
        #expect(h.model.taps.isEmpty)
    }

    @Test("Saída some (nenhum dispositivo): todos os taps são desfeitos sem erro")
    func outputGone() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        let old = try #require(h.tap(spotify.id))
        h.output.switchTo(AudioDeviceID(kAudioObjectUnknown), name: "Saída")
        #expect(old.isStopped)
        #expect(h.model.taps.isEmpty)
        #expect(h.model.tapErrors.isEmpty)
    }

    @Test("Tap de app oculto da lista também muda de saída")
    func hiddenAppFollowsOutput() throws {
        let h = Harness()
        let agent = app("com.logi.agent", "Logi", regular: false)
        h.source.send([agent])
        h.model.setVolume(0.5, for: agent)
        h.output.switchTo(77, name: "AirPods")
        #expect(try #require(h.tap(agent.id)).outputDeviceID == 77)
    }

    @Test("Sem dispositivo de saída: não intercepta e não mostra erro")
    func noOutputDevice() {
        let h = Harness { $0.output.deviceID = AudioDeviceID(kAudioObjectUnknown) }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        #expect(h.model.taps.isEmpty)
        #expect(h.model.tapErrors.isEmpty)
    }

    @Test("Desfazer tudo (ao sair ou trocar a saída) para os taps e limpa os medidores")
    func tearDownAll() throws {
        let h = Harness()
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.tap(spotify.id)?.outputPeaks = (0.4, 0.4)
        h.model.updateLevels()
        #expect(h.model.levels[spotify.id] != nil)
        let tap = try #require(h.tap(spotify.id))
        h.model.tearDownAllTaps()
        #expect(tap.isStopped)
        #expect(h.model.levels.isEmpty)
    }
}

@MainActor
@Suite("MixerModel: falhas ao interceptar")
struct TapErrorTests {
    let spotify = app("com.spotify.client", "Spotify", playing: true)

    @Test("Falha fica registrada na linha do app, com o ajuste salvo")
    func recordsError() {
        let h = Harness { $0.taps.shouldFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        #expect(h.model.tapErrors[spotify.id] == FakeError().description)
        #expect(h.model.taps.isEmpty)
        #expect(h.model.setting(for: spotify).volume == 0.5)
    }

    @Test("Falha num app não afeta os outros")
    func isolatedPerApp() {
        let h = Harness()
        let safari = app("com.apple.Safari", "Safari", playing: true)
        h.source.send([spotify, safari])
        h.model.setVolume(0.5, for: safari)
        h.taps.shouldFail = true
        h.model.setVolume(0.5, for: spotify)
        #expect(h.model.tapErrors.keys.sorted() == [spotify.id])
        #expect(h.model.taps[safari.id] != nil)
    }

    @Test("Tentar de novo com sucesso limpa o erro")
    func retrySucceeds() {
        let h = Harness { $0.taps.shouldFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.taps.shouldFail = false
        h.model.retry(spotify)
        #expect(h.model.tapErrors.isEmpty)
        #expect(h.model.taps[spotify.id] != nil)
    }

    @Test("Tentar de novo e falhar mantém o erro")
    func retryFails() {
        let h = Harness { $0.taps.shouldFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.model.retry(spotify)
        #expect(h.model.tapErrors[spotify.id] != nil)
    }

    @Test("Reset limpa o erro")
    func resetClears() {
        let h = Harness { $0.taps.shouldFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.model.reset(spotify)
        #expect(h.model.tapErrors.isEmpty)
    }

    @Test("App que fechou não deixa erro para trás")
    func appQuitClears() {
        let h = Harness { $0.taps.shouldFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.source.send([])
        #expect(h.model.tapErrors.isEmpty)
    }

    @Test("App entrando em chamada limpa o erro")
    func micClears() {
        let h = Harness { $0.taps.shouldFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.source.send([app("com.spotify.client", "Spotify", playing: true, mic: true)])
        #expect(h.model.tapErrors.isEmpty)
    }

    @Test("A lista mudando tenta de novo sozinha")
    func retriesOnListChange() {
        let h = Harness { $0.taps.shouldFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.taps.shouldFail = false
        h.source.send([app("com.spotify.client", "Spotify", playing: false)])
        #expect(h.model.tapErrors.isEmpty)
        #expect(h.model.taps[spotify.id] != nil)
    }
}

@MainActor
@Suite("MixerModel: apps em chamada (microfone aberto)")
struct CallTests {
    let whatsApp = app("net.whatsapp.WhatsApp", "WhatsApp", playing: true, ids: [30])
    var inCall: AudioApp { app("net.whatsapp.WhatsApp", "WhatsApp", playing: true, mic: true, ids: [30]) }

    @Test("App em chamada nunca é interceptado, mesmo com ajuste salvo")
    func neverTapped() {
        let h = Harness(savedSettings: [whatsApp.id: AppSetting(volume: 0.3)])
        h.source.send([inCall])
        #expect(h.model.taps.isEmpty)
        #expect(h.model.setting(for: inCall).volume == 0.3)
    }

    @Test("Começar uma chamada desfaz o tap existente e apaga o medidor")
    func callStartsReleasesTap() throws {
        let h = Harness()
        h.source.send([whatsApp])
        h.model.setVolume(0.5, for: whatsApp)
        h.model.updateLevels()
        let tap = try #require(h.tap(whatsApp.id))
        h.source.send([inCall])
        #expect(tap.isStopped)
        #expect(h.model.taps.isEmpty)
        #expect(h.model.levels[whatsApp.id] == nil)
    }

    @Test("Quando a chamada termina, o ajuste salvo volta a valer")
    func callEndsRestores() throws {
        let h = Harness()
        h.source.send([whatsApp])
        h.model.setVolume(0.5, for: whatsApp)
        h.source.send([inCall])
        h.source.send([whatsApp])
        try #expect(abs(try #require(h.tap(whatsApp.id)).targetGain - AppSetting(volume: 0.5).gain) < 0.000_1)
    }
}

@MainActor
@Suite("MixerModel: saída e volume geral")
struct OutputTests {
    @Test("Nome, controle de volume e volume inicial vêm do dispositivo")
    func initialState() {
        let h = Harness {
            $0.output.volume = 0.3
            $0.output.muted = true
        }
        #expect(h.model.outputName == "Alto-falantes do MacBook")
        #expect(h.model.hasMasterControl)
        #expect(h.model.masterVolume == 0.3)
        #expect(h.model.masterMuted)
    }

    @Test("Saída sem controle de volume (ex.: HDMI)")
    func noVolumeControl() {
        let h = Harness()
        h.output.switchTo(90, name: "LG HDMI", hasVolume: false)
        #expect(!h.model.hasMasterControl)
        #expect(h.model.outputName == "LG HDMI")
    }

    @Test("Mexer no volume geral escreve no dispositivo")
    func setsMasterVolume() {
        let h = Harness()
        h.model.setMasterVolume(0.8)
        #expect(h.output.volumeWrites == [0.8])
        #expect(h.model.masterVolume == 0.8)
        #expect(h.output.muteWrites.isEmpty)
    }

    @Test("Subir o volume geral com a saída muda tira o mudo")
    func masterVolumeUnmutes() {
        let h = Harness()
        h.model.setMasterMuted(true)
        h.model.setMasterVolume(0.4)
        #expect(h.output.muteWrites == [true, false])
        #expect(!h.model.masterMuted)
    }

    @Test("Volume geral em 0 com a saída muda não tira o mudo")
    func masterZeroKeepsMute() {
        let h = Harness()
        h.model.setMasterMuted(true)
        h.model.setMasterVolume(0)
        #expect(h.model.masterMuted)
    }

    @Test("Mudança de volume feita fora do app aparece no popover")
    func externalChange() {
        let h = Harness()
        h.output.externalVolumeChange(0.15, muted: true)
        #expect(h.model.masterVolume == 0.15)
        #expect(h.model.masterMuted)
    }
}

@MainActor
@Suite("MixerModel: medidor")
struct MeterTests {
    @Test("Medidor só roda com o popover visível")
    func onlyWhenVisible() {
        let h = Harness()
        #expect(!h.model.isMeterRunning)
        h.model.setPanelVisible(true)
        #expect(h.model.isMeterRunning)
        h.model.setPanelVisible(false)
        #expect(!h.model.isMeterRunning)
    }

    @Test("Avisos repetidos de visibilidade não duplicam o medidor")
    func idempotent() {
        let h = Harness()
        h.model.setPanelVisible(true)
        h.model.setPanelVisible(true)
        #expect(h.model.isMeterRunning)
        h.model.setPanelVisible(false)
        h.model.setPanelVisible(false)
        #expect(!h.model.isMeterRunning)
    }

    @Test("Níveis vêm dos picos de cada tap")
    func levelsFromTaps() throws {
        let h = Harness()
        let spotify = app("com.spotify.client", "Spotify", playing: true)
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        try #require(h.tap(spotify.id)).outputPeaks = (0.6, 0.2)
        h.model.updateLevels()
        #expect(h.model.levels[spotify.id] == AudioLevel(left: 0.6, right: 0.2))
    }

    @Test("App sem tap não tem medidor")
    func noTapNoLevel() {
        let h = Harness()
        h.source.send([app("com.apple.Safari", "Safari", playing: true)])
        h.model.updateLevels()
        #expect(h.model.levels.isEmpty)
    }

    @Test("Liberar o tap em 100% apaga o medidor")
    func releaseClearsLevel() throws {
        let h = Harness()
        let spotify = app("com.spotify.client", "Spotify", playing: true)
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.model.updateLevels()
        h.model.reset(spotify)
        h.scheduler.runAll()
        #expect(h.model.levels[spotify.id] == nil)
    }
}

@MainActor
@Suite("MixerModel: persistência")
struct PersistenceTests {
    @Test("Ajustes sobrevivem a reiniciar o app")
    func survivesRestart() {
        let h = Harness()
        let spotify = app("com.spotify.client", "Spotify", playing: true)
        h.source.send([spotify])
        h.model.setVolume(0.25, for: spotify)
        h.model.toggleMute(for: spotify)

        let data = h.defaults.data(forKey: MixerModel.defaultsKey)
        let restarted = Harness(rawSettings: data)
        #expect(restarted.model.setting(for: spotify) == AppSetting(volume: 0.25, muted: true))
    }

    @Test("Ajuste em 100% não é gravado")
    func defaultNotPersisted() {
        let h = Harness()
        let spotify = app("com.spotify.client", "Spotify", playing: true)
        h.source.send([spotify])
        h.model.setVolume(1, for: spotify)
        #expect(h.persisted.isEmpty)
    }

    @Test("Ajuste salvo acima de 200% (teto antigo de 300%) é lido como 200%")
    func clampsOldBoost() throws {
        let h = Harness(savedSettings: ["com.spotify.client": AppSetting(volume: 2.7)])
        #expect(h.model.settings["com.spotify.client"] == AppSetting(volume: 2))
        h.source.send([app("com.spotify.client", "Spotify", playing: true)])
        #expect(try #require(h.tap("com.spotify.client")).targetGain == 2)
    }

    @Test("Dados corrompidos não derrubam o app: começa sem ajustes")
    func corruptData() {
        let h = Harness(rawSettings: Data("isso não é json".utf8))
        #expect(h.model.settings.isEmpty)
    }

    @Test("Ajuste de app que não está aberto fica guardado")
    func keepsSettingsForClosedApps() {
        let h = Harness(savedSettings: ["com.closed.app": AppSetting(volume: 0.2)])
        h.source.send([app("com.spotify.client")])
        #expect(h.model.settings["com.closed.app"] == AppSetting(volume: 0.2))
    }
}

@MainActor
@Suite("MixerModel: consumo de bateria")
struct PollingTests {
    @Test("Sem aba aberta e sem app ajustado, nada fica checando o áudio")
    func idleDoesNotPoll() {
        let h = Harness()
        h.source.send([app("com.spotify.client", "Spotify", playing: true)])
        #expect(h.source.pollInterval == nil)
    }

    @Test("Aba aberta checa a cada segundo; ao fechar, para")
    func visiblePolls() {
        let h = Harness()
        h.model.setPanelVisible(true)
        #expect(h.source.pollInterval == MixerModel.visiblePollInterval)
        h.model.setPanelVisible(false)
        #expect(h.source.pollInterval == nil)
    }

    @Test("App passando pelo mixer mantém uma checagem leve para notar chamadas")
    func tappedAppPollsInBackground() {
        let h = Harness(savedSettings: ["com.spotify.client": AppSetting(volume: 0.5)])
        h.source.send([app("com.spotify.client", "Spotify", playing: true)])
        #expect(h.source.pollInterval == MixerModel.backgroundPollInterval)
        h.source.send([])
        #expect(h.source.pollInterval == nil)
    }
}

@MainActor
@Suite("MixerModel: tap suspenso enquanto o app não toca")
struct TapSuspensionTests {
    let music = app("com.apple.Music", "Música", playing: true)
    var paused: AudioApp { app("com.apple.Music", "Música", playing: false, ids: music.processObjectIDs) }

    @Test("App ajustado que para de tocar tem o tap suspenso depois do atraso, não desfeito")
    func suspendsAfterSilence() throws {
        let h = Harness(savedSettings: [music.id: AppSetting(volume: 0.45)])
        h.source.send([music])
        let tap = try #require(h.tap(music.id))
        #expect(!tap.isSuspended)

        h.source.send([paused])
        #expect(!tap.isSuspended)
        #expect(h.scheduler.scheduled.last?.delay == MixerModel.suspendDelay)
        h.scheduler.runAll()
        #expect(tap.isSuspended)
        #expect(!tap.isStopped)
        #expect(h.model.taps[music.id] === tap)
    }

    @Test("Ao voltar a tocar, o mesmo tap retoma na hora")
    func resumesOnPlay() throws {
        let h = Harness(savedSettings: [music.id: AppSetting(volume: 0.45)])
        h.source.send([paused])
        h.scheduler.runAll()
        let tap = try #require(h.tap(music.id))
        #expect(tap.isSuspended)

        h.source.send([music])
        #expect(!tap.isSuspended)
        #expect(h.taps.created.count == 1)
    }

    @Test("Pausa curta: voltar a tocar antes do atraso cancela a suspensão")
    func shortPauseKeepsRunning() throws {
        let h = Harness(savedSettings: [music.id: AppSetting(volume: 0.45)])
        h.source.send([music])
        let tap = try #require(h.tap(music.id))
        h.source.send([paused])
        h.source.send([music])
        h.scheduler.runAll()
        #expect(!tap.isSuspended)
        #expect(tap.suspendCount == 0)
    }

    @Test("Tap suspenso não aparece no medidor")
    func suspendedHasNoLevel() throws {
        let h = Harness(savedSettings: [music.id: AppSetting(volume: 0.45)])
        h.source.send([paused])
        h.scheduler.runAll()
        try #require(h.tap(music.id)).outputPeaks = (0.5, 0.5)
        h.model.updateLevels()
        #expect(h.model.levels[music.id] == nil)
    }
}

@MainActor
@Suite("MixerModel: menos recriações de dispositivo")
struct TapChurnTests {
    let saved = ["dev.electron": AppSetting(volume: 1, muted: true)]
    let call = app("com.apple.FaceTime", playing: true, mic: true)
    func electron(playing: Bool = false, _ ids: [AudioObjectID] = [10]) -> AudioApp {
        app("dev.electron", playing: playing, ids: ids)
    }

    @Test("App ajustado que abre em silêncio ganha um tap já parado, e ele liga ao tocar")
    func silentAppStartsSuspended() throws {
        let h = Harness(savedSettings: saved)
        h.source.send([electron()])
        let tap = try #require(h.tap("dev.electron"))
        #expect(tap.startedSuspended)
        h.source.send([electron(playing: true)])
        #expect(!tap.isSuspended)
        #expect(h.taps.created.count == 1)
    }

    @Test("App que já abre tocando ganha um tap ligado")
    func playingAppStartsRunning() throws {
        let h = Harness(savedSettings: saved)
        h.source.send([electron(playing: true)])
        #expect(try #require(h.tap("dev.electron")).startedSuspended == false)
    }

    @Test("Em chamada, fechar e reabrir o app reaproveita o tap com os processos novos")
    func reopenDuringCallReusesTap() throws {
        let h = Harness(savedSettings: saved)
        h.source.send([call, electron(playing: true)])
        let tap = try #require(h.tap("dev.electron"))
        for id in AudioObjectID(11)...13 {
            h.source.send([call])
            #expect(tap.isSuspended && !tap.isStopped)
            h.source.send([call, electron(playing: true, [id])])
            #expect(!tap.isSuspended)
            #expect(tap.processObjectIDs == [id])
        }
        #expect(h.taps.created.count == 1)
    }

    @Test("Quando a chamada termina, o tap do app fechado é desfeito")
    func callEndReleasesClosedApp() throws {
        let h = Harness(savedSettings: saved)
        h.source.send([call, electron()])
        let tap = try #require(h.tap("dev.electron"))
        h.source.send([call])
        #expect(!tap.isStopped)
        h.source.send([])
        #expect(tap.isStopped)
        #expect(h.model.taps.isEmpty)
    }

    @Test("Sem chamada, fechar o app desfaz o tap na hora")
    func closeWithoutCall() throws {
        let h = Harness(savedSettings: saved)
        h.source.send([electron()])
        let tap = try #require(h.tap("dev.electron"))
        h.source.send([])
        #expect(tap.isStopped)
    }

    @Test("Em chamada, esquecer os apps fechados desfaz o tap guardado")
    func forgetReleasesKeptTap() throws {
        let h = Harness(savedSettings: saved)
        h.source.send([call, electron()])
        let tap = try #require(h.tap("dev.electron"))
        h.source.send([call])
        h.model.forgetClosedApps()
        #expect(tap.isStopped)
    }

    @Test("Troca de saída em chamada: app em silêncio só é recriado quando toca")
    func outputChangeWaitsForPlayback() throws {
        let h = Harness(savedSettings: saved)
        h.source.send([call, electron()])
        let old = try #require(h.tap("dev.electron"))
        h.output.switchTo(77, name: "Headset")
        #expect(h.taps.created.count == 1)
        #expect(old.isSuspended && !old.isStopped)

        h.source.send([call, electron(playing: true)])
        #expect(old.isStopped)
        #expect(h.tap("dev.electron")?.outputDeviceID == 77)
        #expect(h.tap("dev.electron")?.isSuspended == false)
    }

    @Test("Troca de saída em chamada: o tap adiado é recriado quando ela termina")
    func outputChangeAppliedAfterCall() throws {
        let h = Harness(savedSettings: saved)
        h.source.send([call, electron()])
        h.output.switchTo(77, name: "Headset")
        h.source.send([electron()])
        #expect(h.tap("dev.electron")?.outputDeviceID == 77)
        #expect(h.taps.created.count == 2)
    }

    @Test("Troca de saída em chamada: app tocando muda de saída na hora")
    func outputChangePlayingDuringCall() throws {
        let h = Harness(savedSettings: saved)
        h.source.send([call, electron(playing: true)])
        h.output.switchTo(77, name: "Headset")
        #expect(h.tap("dev.electron")?.outputDeviceID == 77)
    }
}
