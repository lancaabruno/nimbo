import Testing
@testable import NimboMixer

@Suite("Apresentação das linhas")
struct RowPresentationTests {
    // MARK: Slider grudando em 100%

    @Test("Perto de 100% gruda em 100%", arguments: [0.961, 0.98, 1.0, 1.02, 1.039])
    func snapsToHundred(raw: Double) {
        #expect(RowPresentation.snappedVolume(raw) == 1)
    }

    @Test("Fora da faixa de 4% não gruda", arguments: [0.95, 0.96, 1.04, 1.05, 0.5, 2.0])
    func doesNotSnap(raw: Double) {
        #expect(RowPresentation.snappedVolume(raw) == Float(raw))
    }

    @Test("Valor fora de 0…200% é limitado")
    func clampsRaw() {
        #expect(RowPresentation.snappedVolume(-0.2) == 0)
        #expect(RowPresentation.snappedVolume(5) == 2)
        #expect(RowPresentation.snappedVolume(2.5) == 2)
    }

    // MARK: Passos de 5% (teclado / VoiceOver)

    @Test("Sobe e desce 5%")
    func steps() {
        #expect(RowPresentation.steppedVolume(from: AppSetting(volume: 0.5), direction: 1) == 0.55)
        #expect(RowPresentation.steppedVolume(from: AppSetting(volume: 0.5), direction: -1) == 0.45)
    }

    @Test("Arredonda para múltiplos de 5%")
    func roundsToStep() {
        #expect(RowPresentation.steppedVolume(from: AppSetting(volume: 0.52), direction: 1) == 0.55)
        #expect(RowPresentation.steppedVolume(from: AppSetting(volume: 0.52), direction: -1) == 0.45)
    }

    @Test("No mudo o passo parte do nível salvo (o que o slider mostra)")
    func stepFromMuted() {
        #expect(RowPresentation.steppedVolume(from: AppSetting(volume: 0.8, muted: true), direction: 1) == 0.85)
        #expect(RowPresentation.steppedVolume(from: AppSetting(volume: 0.8, muted: true), direction: -1) == 0.75)
    }

    @Test("Não passa dos limites")
    func stepClamps() {
        #expect(RowPresentation.steppedVolume(from: AppSetting(volume: 0), direction: -1) == 0)
        #expect(RowPresentation.steppedVolume(from: AppSetting(volume: 2), direction: 1) == 2)
        #expect(RowPresentation.steppedVolume(from: AppSetting(volume: 1.98), direction: 1) == 2)
        #expect(RowPresentation.steppedMasterVolume(1, direction: 1) == 1)
        #expect(RowPresentation.steppedMasterVolume(0, direction: -1) == 0)
        #expect(RowPresentation.steppedMasterVolume(0.5, direction: 1) == 0.55)
    }

    // MARK: Textos

    @Test("Percentual arredondado", arguments: [
        (Float(0), "0%"), (0.5, "50%"), (1, "100%"), (1.234, "123%"), (2, "200%"), (0.004, "0%"), (0.996, "100%"),
    ])
    func percent(value: Float, text: String) {
        #expect(RowPresentation.percent(value) == text)
    }

    @Test("VoiceOver lê o volume real, não a fração do trilho")
    func accessibilityValue() {
        #expect(RowPresentation.accessibilityValue(volume: 1, muted: false) == "100%")
        #expect(RowPresentation.accessibilityValue(volume: 2.5, muted: false) == "250%")
        #expect(RowPresentation.accessibilityValue(volume: 0.8, muted: true) == "Mudo")
    }

    @Test("Ao lado do slider: percentual, ou Mudo")
    func volumeLabel() {
        #expect(RowPresentation.volumeLabel(volume: 0.8, muted: false) == "80%")
        #expect(RowPresentation.volumeLabel(volume: 0.8, muted: true) == "Mudo")
        #expect(RowPresentation.volumeLabel(volume: 0, muted: false) == "0%")
    }

    @Test("Ícone acompanha o nível", arguments: [
        (Float(0), "speaker.fill"),
        (0.004, "speaker.fill"),
        (0.1, "speaker.wave.1.fill"),
        (0.339, "speaker.wave.1.fill"),
        (0.34, "speaker.wave.2.fill"),
        (0.669, "speaker.wave.2.fill"),
        (0.67, "speaker.wave.3.fill"),
        (1, "speaker.wave.3.fill"),
        (3, "speaker.wave.3.fill"),
    ])
    func volumeSymbol(volume: Float, symbol: String) {
        #expect(RowPresentation.volumeSymbol(volume: volume, muted: false) == symbol)
    }

    @Test("Mudo sempre mostra o alto-falante cortado", arguments: [0, 0.5, 3] as [Float])
    func mutedSymbol(volume: Float) {
        #expect(RowPresentation.volumeSymbol(volume: volume, muted: true) == "speaker.slash.fill")
    }

    @Test("Textos cabem na linha de status (uma linha em ~250 pt)")
    func shortTexts() {
        for text in [RowPresentation.micNotice, RowPresentation.errorNotice + " Tentar de novo"] {
            #expect(text.count <= 45, "\(text)")
        }
        #expect(RowPresentation.micBadge == "Microfone em uso")
    }

    // MARK: Linha de status

    @Test("Erro tem prioridade sobre o medidor")
    func errorFirst() {
        let status = RowPresentation.status(
            isUsingMic: false, setting: AppSetting(volume: 0.5), error: "falhou", level: AudioLevel(left: 1, right: 1)
        )
        #expect(status == .error("falhou"))
    }

    @Test("Em chamada com ajuste salvo mostra o aviso")
    func callNotice() {
        #expect(RowPresentation.status(isUsingMic: true, setting: AppSetting(volume: 0.5), error: nil, level: nil) == .callNotice)
    }

    @Test("Em chamada sem ajuste não mostra nada")
    func callWithoutSetting() {
        #expect(RowPresentation.status(isUsingMic: true, setting: AppSetting(), error: nil, level: nil) == .empty)
    }

    @Test("App interceptado mostra o medidor")
    func meter() {
        let level = AudioLevel(left: 0.3, right: 0.2)
        #expect(RowPresentation.status(isUsingMic: false, setting: AppSetting(volume: 0.5), error: nil, level: level) == .meter(level))
    }

    @Test("App sem tap fica vazio (mas a linha mantém a altura)")
    func empty() {
        #expect(RowPresentation.status(isUsingMic: false, setting: AppSetting(), error: nil, level: nil) == .empty)
    }
}
