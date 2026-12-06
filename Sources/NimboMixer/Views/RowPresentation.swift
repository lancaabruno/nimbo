import Foundation

/// Regras de apresentação das linhas, separadas das views para poderem ser testadas.
enum RowPresentation {
    /// Passo do ajuste por teclado / VoiceOver.
    static let step: Float = 0.05
    /// Distância de 100% dentro da qual o slider "gruda" em 100%.
    static let snapDistance: Double = 0.04

    /// Valor do slider → volume salvo ("gruda" em 100% para facilitar voltar ao original).
    static func snappedVolume(_ raw: Double) -> Float {
        let clamped = max(0, min(raw, Double(AppSetting.maxVolume)))
        return abs(clamped - 1) < snapDistance ? 1 : Float(clamped)
    }

    /// Volume depois de um passo para cima (+1) ou para baixo (−1), arredondado a múltiplos de 5%.
    /// No mudo parte do nível salvo (é o que o slider mostra).
    static func steppedVolume(from setting: AppSetting, direction: Int) -> Float {
        let base = setting.volume
        let next = ((base + Float(direction) * step) * 20).rounded() / 20
        return max(0, min(next, AppSetting.maxVolume))
    }

    /// Volume geral (0…1) depois de um passo.
    static func steppedMasterVolume(_ volume: Float, direction: Int) -> Float {
        max(0, min(1, ((volume + Float(direction) * step) * 20).rounded() / 20))
    }

    static func percent(_ value: Float) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    /// Texto ao lado do slider.
    static func volumeLabel(volume: Float, muted: Bool) -> String {
        muted ? "Mudo" : percent(volume)
    }

    /// Ícone do botão de mudo: reflete o nível (como o alto-falante do macOS).
    /// `reference` é o volume "cheio" (1 = 100%); acima dele continua com 3 ondas.
    static func volumeSymbol(volume: Float, muted: Bool, reference: Float = 1) -> String {
        if muted { return "speaker.slash.fill" }
        let level = volume / reference
        if level < 0.005 { return "speaker.fill" }
        if level < 0.34 { return "speaker.wave.1.fill" }
        if level < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    // MARK: Textos

    static let micBadge = "Microfone em uso"
    static let micHelp = "Com o microfone aberto (chamada, gravação…), o mixer não mexe neste app "
        + "para não atrapalhar. Ajuste o volume no próprio app ou no volume geral."
    static let micNotice = "Seu ajuste volta quando o microfone fechar."
    static let errorNotice = "Não foi possível ajustar."
    static let emptyTitle = "Nenhum app com áudio aberto"
    static let emptyDetail = "Toque algo e o app aparece aqui."
    static let noMasterControl = "Esta saída não permite ajustar o volume pelo Mac."
    static let resetAll = "Voltar tudo para 100%"
    static let pin = "Fixar no topo"
    static let unpin = "Desafixar"
    static let hide = "Ocultar"
    static let nothingPlaying = "Nada tocando agora."

    static func idleSectionTitle(count: Int) -> String {
        "Sem áudio agora (\(count))"
    }

    static func showHiddenTitle(count: Int) -> String {
        switch count {
        case 0: return "Mostrar apps ocultos"
        case 1: return "Mostrar apps ocultos (1 app)"
        default: return "Mostrar apps ocultos (\(count) apps)"
        }
    }

    static func forgetClosedTitle(count: Int) -> String {
        switch count {
        case 0: return "Esquecer ajustes de apps fechados"
        case 1: return "Esquecer ajustes de apps fechados (1 app)"
        default: return "Esquecer ajustes de apps fechados (\(count) apps)"
        }
    }

    /// Valor lido pelo VoiceOver.
    static func accessibilityValue(volume: Float, muted: Bool) -> String {
        muted ? "Mudo" : percent(volume)
    }

    /// O que a linha de altura fixa abaixo do slider mostra.
    enum Status: Equatable {
        case error(String)
        case callNotice
        case meter(AudioLevel)
        case empty
    }

    static func status(
        isUsingMic: Bool, setting: AppSetting, error: String?, level: AudioLevel?
    ) -> Status {
        if let error { return .error(error) }
        if isUsingMic, !setting.isDefault { return .callNotice }
        if let level { return .meter(level) }
        return .empty
    }
}
