import Foundation
import Testing
@testable import NimboCore

@Suite("Indicadores do sistema")
struct SystemIndicatorTests {
    @Test("Teclas andam 1/16, ou 1/64 com ⌥⇧, sem passar dos limites")
    func steps() {
        #expect(LevelStep.next(from: 0.5, up: true, fine: false) == 9.0 / 16)
        #expect(LevelStep.next(from: 0.5, up: false, fine: true) == 31.0 / 64)
        #expect(LevelStep.next(from: 1, up: true, fine: false) == 1)
        #expect(LevelStep.next(from: 0, up: false, fine: false) == 0)
        // Valor solto de um slider encaixa no degrau mais próximo.
        #expect(LevelStep.next(from: 0.52, up: true, fine: false) == 9.0 / 16)
    }

    @Test("Ícone do alto-falante segue o nível e o mudo")
    func speaker() {
        #expect(LevelStep.speakerSymbol(level: 0.8, muted: true) == "speaker.slash.fill")
        #expect(LevelStep.speakerSymbol(level: 0, muted: false) == "speaker.slash.fill")
        #expect(LevelStep.speakerSymbol(level: 0.2, muted: false) == "speaker.wave.1.fill")
        #expect(LevelStep.speakerSymbol(level: 0.9, muted: false) == "speaker.wave.3.fill")
    }

    @Test("Carga Bluetooth: menor fone, ou a principal")
    func battery() {
        let json = """
        {"SPBluetoothDataType": [{"device_connected": [
          {"MX Keys Mini": {"device_address": "DF:2D:5C:CB:4D:DD", "device_minorType": "Keyboard"}},
          {"Liberty 5": {"device_address": "90:BF:D9:68:97:D4", "device_batteryLevelMain": "100%"}},
          {"AirPods": {"device_address": "AA:BB:CC:DD:EE:FF", "device_batteryLevelLeft": "80%",
                       "device_batteryLevelRight": "65%", "device_batteryLevelCase": "30%"}}
        ]}]}
        """
        let data = Data(json.utf8)
        #expect(BluetoothBattery.level(in: data, address: "90-bf-d9-68-97-d4") == 100)
        #expect(BluetoothBattery.level(in: data, address: "AA:BB:CC:DD:EE:FF") == 65)
        #expect(BluetoothBattery.level(in: data, address: "DF:2D:5C:CB:4D:DD") == nil)
    }

    @Test("Foco ativo com nome e símbolo do modo")
    func focusMode() throws {
        let assertions = Data("""
        {"data": [{"storeAssertionRecords": [{"assertionDetails":
          {"assertionDetailsModeIdentifier": "com.apple.focus.work"}}]}]}
        """.utf8)
        let configurations = Data("""
        {"data": [{"modeConfigurations": {"com.apple.focus.work": {"mode":
          {"name": "Trabalho", "modeIdentifier": "com.apple.focus.work", "symbolImageName": "briefcase.fill"}}}}]}
        """.utf8)
        let mode = try #require(FocusModeInfo.active(assertions: assertions, configurations: configurations))
        #expect(mode.name == "Trabalho")
        #expect(mode.symbol == "briefcase.fill")
        #expect(FocusModeInfo.active(assertions: Data(#"{"data": [{"storeAssertionRecords": []}]}"#.utf8),
                                     configurations: configurations) == nil)
        let fallback = FocusModeInfo.active(assertions: assertions, configurations: nil)
        #expect(fallback?.symbol == "person.lanyardcard.fill")
    }

    @Test("Foco já desligado (só no histórico de invalidações) não conta como ativo")
    func focusModeTurnedOff() {
        let assertions = Data("""
        {"data": [{"storeAssertionRecords": [], "storeInvalidationRecords": [{"invalidationAssertion":
          {"assertionDetails": {"assertionDetailsModeIdentifier": "com.apple.donotdisturb.mode.default"}}}]}]}
        """.utf8)
        #expect(FocusModeInfo.active(assertions: assertions, configurations: nil) == nil)
        let noRecords = Data("""
        {"data": [{"storeInvalidationRecords": [{"invalidationAssertion":
          {"assertionDetails": {"assertionDetailsModeIdentifier": "com.apple.donotdisturb.mode.default"}}}]}]}
        """.utf8)
        #expect(FocusModeInfo.active(assertions: noRecords, configurations: nil) == nil)
    }

    @Test("Esconde o item do sistema e devolve o valor original depois")
    func menuBar() {
        #expect(ControlCenterItem.plan(managed: true, current: 2, original: nil) == .hide(rememberingOriginal: .some(2)))
        #expect(ControlCenterItem.plan(managed: true, current: nil, original: nil) == .hide(rememberingOriginal: .some(nil)))
        #expect(ControlCenterItem.plan(managed: true, current: 8, original: .some(2)) == .none)
        #expect(ControlCenterItem.plan(managed: true, current: 8, original: nil) == .remember(8))
        // O usuário mudou de volta no sistema enquanto o Nimbo cuidava: esconde de novo sem perder o original.
        #expect(ControlCenterItem.plan(managed: true, current: 18, original: .some(2)) == .hide(rememberingOriginal: nil))
        #expect(ControlCenterItem.plan(managed: false, current: 8, original: .some(2)) == .restore(2))
        #expect(ControlCenterItem.plan(managed: false, current: 8, original: .some(nil)) == .restore(nil))
        #expect(ControlCenterItem.plan(managed: false, current: 8, original: .some(8)) == .forget)
        #expect(ControlCenterItem.plan(managed: false, current: 2, original: nil) == .none)
    }

    @Test("Reconhece o aviso de AirDrop e lê as ações")
    func airDrop() {
        let texts = ["AirDrop", "Ana gostaria de compartilhar uma foto.", "AirDrop"]
        #expect(AirDropPrompt.isAirDrop(texts: texts, actions: ["AXPress", "Name:Aceitar\nTarget:0x0\nSelector:(null)"]))
        #expect(!AirDropPrompt.isAirDrop(texts: ["Mensagens", "Oi"], actions: ["Name:Accept"]))
        #expect(!AirDropPrompt.isAirDrop(texts: texts, actions: ["AXPress"]))
        #expect(AirDropPrompt.message(from: texts) == "Ana gostaria de compartilhar uma foto.")
        #expect(AirDropPrompt.actionTitle("Name:Decline\nTarget:0x0") == "Decline")
        #expect(AirDropPrompt.matches("Recusar", AirDropPrompt.declineWords))
    }

    @Test("Indicadores do sistema deixam a notch 5% mais alta")
    func height() {
        let volume = NotchActivity(kind: .volume, priority: .systemIndicator, symbol: "speaker.wave.2.fill",
                                   level: 1.4, accessibilityLabel: "Volume")
        #expect(volume.level == 1)
        #expect(volume.collapsedHeight(header: 40) == 42)
        let music = NotchActivity(kind: .music, priority: .music, symbol: "music.note", accessibilityLabel: "Música")
        #expect(music.collapsedHeight(header: 40) == 40)
    }
}
