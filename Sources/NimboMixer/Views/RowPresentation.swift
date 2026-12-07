import Foundation
import NimboCore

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
        muted ? L10n.t("Mudo", "Muted") : percent(volume)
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

    static var micBadge: String { L10n.t("Microfone em uso", "Microphone in use") }
    static var micHelp: String {
        L10n.t("Com o microfone aberto (chamada, gravação…), o mixer não mexe neste app "
               + "para não atrapalhar. Ajuste o volume no próprio app ou no volume geral.",
               "While the microphone is open (a call, a recording…), the mixer leaves this app alone "
               + "so it doesn't get in the way. Adjust the volume in the app itself or with the main volume.")
    }
    static var micNotice: String { L10n.t("Seu ajuste volta quando o microfone fechar.", "Your setting returns when the microphone closes.") }
    static var errorNotice: String { L10n.t("Não foi possível ajustar.", "Couldn't adjust.") }
    static var emptyTitle: String { L10n.t("Nenhum app com áudio aberto", "No apps with audio open") }
    static var emptyDetail: String { L10n.t("Toque algo e o app aparece aqui.", "Play something and the app shows up here.") }
    static var noMasterControl: String { L10n.t("Esta saída não permite ajustar o volume pelo Mac.", "This output doesn't allow volume control from the Mac.") }
    static var resetAll: String { L10n.t("Voltar tudo para 100%", "Reset all to 100%") }
    static var pin: String { L10n.t("Fixar no topo", "Pin to top") }
    static var unpin: String { L10n.t("Desafixar", "Unpin") }
    static var hide: String { L10n.t("Ocultar", "Hide") }
    static var nothingPlaying: String { L10n.t("Nada tocando agora.", "Nothing playing right now.") }

    static func idleSectionTitle(count: Int) -> String {
        L10n.t("Sem áudio agora (\(count))", "No audio right now (\(count))")
    }

    static func showHiddenTitle(count: Int) -> String {
        switch count {
        case 0: return L10n.t("Mostrar apps ocultos", "Show hidden apps")
        case 1: return L10n.t("Mostrar apps ocultos (1 app)", "Show hidden apps (1 app)")
        default: return L10n.t("Mostrar apps ocultos (\(count) apps)", "Show hidden apps (\(count) apps)")
        }
    }

    static func forgetClosedTitle(count: Int) -> String {
        switch count {
        case 0: return L10n.t("Esquecer ajustes de apps fechados", "Forget settings for closed apps")
        case 1: return L10n.t("Esquecer ajustes de apps fechados (1 app)", "Forget settings for closed apps (1 app)")
        default: return L10n.t("Esquecer ajustes de apps fechados (\(count) apps)", "Forget settings for closed apps (\(count) apps)")
        }
    }

    /// Valor lido pelo VoiceOver.
    static func accessibilityValue(volume: Float, muted: Bool) -> String {
        muted ? L10n.t("Mudo", "Muted") : percent(volume)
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
