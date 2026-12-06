import CoreAudio
import SwiftUI
import Testing
@testable import NimboMixer

private let speakers = OutputDeviceInfo(id: 50, name: "Alto-falantes do MacBook", uid: "BuiltInSpeakerDevice")
private let airPods = OutputDeviceInfo(id: 77, name: "AirPods de Eduardo", uid: "AA-BB")
private let hdmi = OutputDeviceInfo(id: 90, name: "LG HDMI", uid: "HDMI-1")

@Suite("Lista de saídas")
struct OutputDeviceListTests {
    private func candidate(
        _ id: AudioDeviceID, _ name: String, uid: String? = "uid", channels: Int = 2, canBeDefault: Bool = true
    ) -> OutputDeviceInfo.Candidate {
        OutputDeviceInfo.Candidate(id: id, name: name, uid: uid, outputChannels: channels, canBeDefault: canBeDefault)
    }

    @Test("Só entram saídas de verdade que podem ser a padrão")
    func filters() {
        let list = OutputDeviceInfo.selectable([
            candidate(1, "Microfone do MacBook", channels: 0),
            candidate(2, "Dispositivo oculto", canBeDefault: false),
            candidate(3, "Sem UID", uid: nil),
            candidate(4, "Nimbo Mixer Aggregate", uid: "com.lancaabruno.nimbo.mixer.ABC"),
            candidate(5, "Alto-falantes", uid: "spk"),
        ])
        #expect(list == [OutputDeviceInfo(id: 5, name: "Alto-falantes", uid: "spk")])
    }

    @Test("Ordenadas por nome, sem diferenciar maiúsculas")
    func sorted() {
        let list = OutputDeviceInfo.selectable([
            candidate(1, "zebra", uid: "z"), candidate(2, "AirPods", uid: "a"), candidate(3, "fone", uid: "f"),
        ])
        #expect(list.map(\.name) == ["AirPods", "fone", "zebra"])
    }

    @Test("Saída mono também entra")
    func mono() {
        #expect(OutputDeviceInfo.selectable([candidate(1, "Headset", uid: "h", channels: 1)]).count == 1)
    }
}

@MainActor
@Suite("MixerModel: escolher a saída")
struct OutputSelectionTests {
    @Test("Carrega as saídas e a atual ao iniciar")
    func loadsDevices() {
        let h = Harness { $0.output.outputDevices = [speakers, airPods] }
        #expect(h.model.outputDevices == [speakers, airPods])
        #expect(h.model.outputDeviceID == 50)
    }

    @Test("Escolher outra saída troca a padrão do sistema e os taps acompanham")
    func selects() throws {
        let h = Harness { $0.output.outputDevices = [speakers, airPods] }
        let spotify = app("com.spotify.client", "Spotify", playing: true)
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.model.selectOutput(airPods.id)
        #expect(h.output.defaultWrites == [77])
        #expect(h.model.outputDeviceID == 77)
        #expect(h.model.outputName == "AirPods de Eduardo")
        #expect(try #require(h.tap(spotify.id)).outputDeviceID == 77)
    }

    @Test("Escolher a saída que já está em uso não faz nada")
    func selectCurrent() {
        let h = Harness { $0.output.outputDevices = [speakers, airPods] }
        h.model.selectOutput(speakers.id)
        #expect(h.output.defaultWrites.isEmpty)
    }

    @Test("Falha ao trocar mantém a saída atual")
    func selectFails() {
        let h = Harness {
            $0.output.outputDevices = [speakers, airPods]
            $0.output.setDefaultFails = true
        }
        h.model.selectOutput(airPods.id)
        #expect(h.model.outputDeviceID == 50)
        #expect(h.model.outputName == "Alto-falantes do MacBook")
    }

    @Test("Conectar ou desconectar um dispositivo atualiza a lista")
    func devicesChange() {
        let h = Harness()
        h.output.devicesChanged([speakers, airPods, hdmi])
        #expect(h.model.outputDevices.map(\.id) == [50, 77, 90])
        h.output.devicesChanged([speakers])
        #expect(h.model.outputDevices.map(\.id) == [50])
    }

    @Test("Abrir o popover relê a lista")
    func refreshOnOpen() {
        let h = Harness()
        h.output.outputDevices = [speakers, hdmi]
        h.model.setPanelVisible(true)
        #expect(h.model.outputDevices.count == 2)
    }
}

@MainActor
@Suite("MixerModel: voltar tudo e esquecer apps fechados")
struct ResetAllTests {
    let spotify = app("com.spotify.client", "Spotify", playing: true)
    let safari = app("com.apple.Safari", "Safari", playing: true)

    @Test("Voltar tudo para 100% apaga todos os ajustes, inclusive de apps fechados, e libera os taps")
    func resetAll() {
        let h = Harness(savedSettings: ["com.closed.app": AppSetting(volume: 0.2)])
        h.source.send([spotify, safari])
        h.model.setVolume(0.5, for: spotify)
        h.model.toggleMute(for: safari)
        h.model.resetAll()
        #expect(h.model.settings.isEmpty)
        #expect(h.persisted.isEmpty)
        h.scheduler.runAll()
        #expect(h.model.taps.isEmpty)
    }

    @Test("Voltar tudo limpa os erros por app")
    func resetAllClearsErrors() {
        let h = Harness { $0.taps.shouldFail = true }
        h.source.send([spotify])
        h.model.setVolume(0.5, for: spotify)
        h.model.resetAll()
        #expect(h.model.tapErrors.isEmpty)
    }

    @Test("Conta só os ajustes de apps que não estão abertos")
    func closedCount() {
        let h = Harness(savedSettings: [
            "com.closed.a": AppSetting(volume: 0.2), "com.closed.b": AppSetting(muted: true),
            spotify.id: AppSetting(volume: 0.5),
        ])
        h.source.send([spotify])
        #expect(h.model.closedAppSettingsCount == 2)
    }

    @Test("Esquecer apps fechados mantém os ajustes dos abertos")
    func forgetClosed() {
        let h = Harness(savedSettings: ["com.closed.a": AppSetting(volume: 0.2), spotify.id: AppSetting(volume: 0.5)])
        h.source.send([spotify])
        h.model.forgetClosedApps()
        #expect(h.model.settings == [spotify.id: AppSetting(volume: 0.5)])
        #expect(h.persisted == [spotify.id: AppSetting(volume: 0.5)])
        #expect(h.model.closedAppSettingsCount == 0)
        #expect(h.model.taps[spotify.id] != nil)
    }

    @Test("Texto do menu mostra quantos apps", arguments: [
        (0, "Esquecer ajustes de apps fechados"),
        (1, "Esquecer ajustes de apps fechados (1 app)"),
        (4, "Esquecer ajustes de apps fechados (4 apps)"),
    ])
    func forgetTitle(count: Int, title: String) {
        #expect(RowPresentation.forgetClosedTitle(count: count) == title)
    }
}

@Suite("Teclado")
struct KeyboardTests {
    @Test("Setas laterais mudam o volume")
    func arrows() {
        #expect(RowCommand.command(for: .leftArrow, characters: "") == .step(-1))
        #expect(RowCommand.command(for: .rightArrow, characters: "") == .step(1))
    }

    @Test("M (maiúscula ou minúscula) liga/desliga o mudo; 0 volta para 100%")
    func letters() {
        #expect(RowCommand.command(for: KeyEquivalent("m"), characters: "m") == .toggleMute)
        #expect(RowCommand.command(for: KeyEquivalent("M"), characters: "M") == .toggleMute)
        #expect(RowCommand.command(for: KeyEquivalent("0"), characters: "0") == .reset)
    }

    @Test("Outras teclas são ignoradas (ficam para o sistema)", arguments: ["a", "q", "1", " ", ""])
    func ignored(characters: String) {
        #expect(RowCommand.command(for: KeyEquivalent(characters.first ?? "x"), characters: characters) == nil)
        #expect(RowCommand.command(for: .upArrow, characters: "") == nil)
    }

    @Test("↑/↓ andam entre os apps e param nas pontas")
    func moveFocus() {
        let ids = ["a", "b", "c"]
        #expect(RowCommand.moveFocus(from: "a", in: ids, direction: 1) == "b")
        #expect(RowCommand.moveFocus(from: "c", in: ids, direction: 1) == "c")
        #expect(RowCommand.moveFocus(from: "a", in: ids, direction: -1) == "a")
        #expect(RowCommand.moveFocus(from: "b", in: ids, direction: -1) == "a")
    }

    @Test("Sem foco: ↓ começa no primeiro, ↑ no último; foco em app que sumiu recomeça")
    func moveFocusWithoutCurrent() {
        let ids = ["a", "b", "c"]
        #expect(RowCommand.moveFocus(from: nil, in: ids, direction: 1) == "a")
        #expect(RowCommand.moveFocus(from: nil, in: ids, direction: -1) == "c")
        #expect(RowCommand.moveFocus(from: "x", in: ids, direction: 1) == "a")
        #expect(RowCommand.moveFocus(from: "a", in: [], direction: 1) == nil)
    }
}

@MainActor
@Suite("MixerModel: comandos de teclado")
struct KeyboardModelTests {
    let spotify = app("com.spotify.client", "Spotify", playing: true)

    @Test("→ sobe 5%, ← desce 5%")
    func steps() {
        let h = Harness()
        h.source.send([spotify])
        h.model.perform(.step(-1), on: spotify)
        #expect(h.model.setting(for: spotify).volume == 0.95)
        h.model.perform(.step(1), on: spotify)
        h.model.perform(.step(1), on: spotify)
        #expect(h.model.setting(for: spotify).volume == 1.05)
    }

    @Test("M e 0")
    func muteAndReset() {
        let h = Harness()
        h.source.send([spotify])
        h.model.perform(.toggleMute, on: spotify)
        #expect(h.model.setting(for: spotify).muted)
        h.model.perform(.reset, on: spotify)
        #expect(h.model.setting(for: spotify) == AppSetting())
    }

    @Test("Com o microfone aberto o teclado não mexe no app", arguments: [RowCommand.step(1), .step(-1), .toggleMute, .reset])
    func ignoredWhenMic(command: RowCommand) {
        let h = Harness(savedSettings: ["net.whatsapp.WhatsApp": AppSetting(volume: 0.3)])
        let call = app("net.whatsapp.WhatsApp", "WhatsApp", playing: true, mic: true)
        h.source.send([call])
        h.model.perform(command, on: call)
        #expect(h.model.setting(for: call) == AppSetting(volume: 0.3))
    }
}
