import Foundation
import Observation
import SwiftUI

/// Cor de destaque do Nimbo, escolhida num espectro de matizes. Muda só a cor: o fundo preto,
/// o texto e os estados de aviso (laranja, vermelho de pico) continuam iguais. Saturação e
/// brilho ficam claros o bastante para texto preto por cima (botões em cápsula) e para
/// aparecer sobre o preto da notch, em qualquer matiz.
public struct AccentTheme: Hashable, Identifiable, Sendable {
    /// Matiz de 0 a 1, arredondado a 1°: a mesma cor sempre tem o mesmo valor salvo.
    public let hue: Double
    public let saturation: Double
    public let brightness: Double

    public init(hue: Double, saturation: Double = AccentTheme.spectrumSaturation, brightness: Double = 1) {
        let wrapped = hue - hue.rounded(.down)
        self.hue = (wrapped * 360).rounded() / 360
        self.saturation = min(1, max(0, saturation))
        self.brightness = min(1, max(0, brightness))
    }

    /// Saturação das cores do espectro: viva, mas com contraste para texto preto em toda matiz.
    public static let spectrumSaturation = 0.62

    /// As cores de antes, como atalhos ao lado do espectro (e para quem já tinha uma escolhida).
    public static let mint = AccentTheme(rgb: (0.65, 0.94, 0.77))
    public static let red = AccentTheme(rgb: (1.0, 0.3, 0.3))
    public static let ocean = AccentTheme(rgb: (0.16, 0.56, 1.0))
    public static let cherry = AccentTheme(rgb: (1.0, 0.52, 0.72))
    public static let purple = AccentTheme(rgb: (0.62, 0.46, 1.0))
    public static let presets: [AccentTheme] = [.mint, .ocean, .purple, .cherry, .red]
    static let legacyNames: [String: AccentTheme] = ["mint": .mint, "red": .red, "ocean": .ocean, "cherry": .cherry, "purple": .purple]

    init(rgb: (r: Double, g: Double, b: Double)) {
        let maxC = max(rgb.r, rgb.g, rgb.b), minC = min(rgb.r, rgb.g, rgb.b), delta = maxC - minC
        var h = 0.0
        if delta > 0 {
            if maxC == rgb.r { h = ((rgb.g - rgb.b) / delta).truncatingRemainder(dividingBy: 6) }
            else if maxC == rgb.g { h = (rgb.b - rgb.r) / delta + 2 }
            else { h = (rgb.r - rgb.g) / delta + 4 }
            h /= 6
            if h < 0 { h += 1 }
        }
        self.init(hue: h, saturation: maxC == 0 ? 0 : delta / maxC, brightness: maxC)
    }

    public var id: String { "\(hue)-\(saturation)-\(brightness)" }

    public var rgb: (r: Double, g: Double, b: Double) {
        let h = hue * 6, c = brightness * saturation
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1)), m = brightness - c
        let (r, g, b): (Double, Double, Double)
        switch h {
        case ..<1: (r, g, b) = (c, x, 0)
        case ..<2: (r, g, b) = (x, c, 0)
        case ..<3: (r, g, b) = (0, c, x)
        case ..<4: (r, g, b) = (0, x, c)
        case ..<5: (r, g, b) = (x, 0, c)
        default: (r, g, b) = (c, 0, x)
        }
        return (r + m, g + m, b + m)
    }

    public var name: String {
        switch self {
        case .mint: L10n.t("Menta", "Mint")
        case .red: L10n.t("Vermelho", "Red")
        case .ocean: L10n.t("Azul oceano", "Ocean Blue")
        case .cherry: L10n.t("Rosa cereja", "Cherry Pink")
        case .purple: L10n.t("Roxo profundo", "Deep Purple")
        default: L10n.t("Personalizada (\(Int((hue * 360).rounded()))°)", "Custom (\(Int((hue * 360).rounded()))°)")
        }
    }

    /// Para salvar: matiz, saturação e brilho.
    var storage: [Double] { [hue, saturation, brightness] }

    init?(storage: [Double]) {
        guard storage.count == 3, storage.allSatisfy({ $0.isFinite }) else { return nil }
        self.init(hue: storage[0], saturation: storage[1], brightness: storage[2])
    }

    /// A cor de destaque.
    public var color: Color { Color(red: rgb.r, green: rgb.g, blue: rgb.b) }

    /// Versão escura e saturada (pés do Bittie).
    public var deep: Color {
        func d(_ c: Double) -> Double { max(0, c * 0.8 - (1 - c) * 0.6) }
        return Color(red: d(rgb.r), green: d(rgb.g), blue: d(rgb.b))
    }

    /// Cinza claro puxado para o destaque (sombra de um corpo branco).
    public var shade: Color {
        func s(_ c: Double) -> Double { 0.8 * 0.6 + c * 0.4 }
        return Color(red: s(rgb.r), green: s(rgb.g), blue: s(rgb.b))
    }
}

/// Os mascotes que podem morar na notch.
public enum MascotCharacter: String, CaseIterable, Identifiable, Sendable {
    case nimbo, bittie, blake, zen, echo
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .nimbo: "Nimbo"
        case .bittie: "Bittie"
        case .blake: "Blake"
        case .zen: "Zen"
        case .echo: "Echo"
        }
    }
    public var summary: String {
        switch self {
        case .nimbo: L10n.t("Uma nuvem pequena", "A little cloud")
        case .bittie: L10n.t("Um bichinho de 8 bits", "A little 8-bit critter")
        case .blake: L10n.t("Um robô calmo e sério", "A calm, serious robot")
        case .zen: L10n.t("Um gato malhado e curioso", "A curious tabby cat")
        case .echo: L10n.t("Um orbe de ondas que reage", "An orb of waves that reacts")
        }
    }
}

/// Tema e mascote escolhidos, persistidos localmente. Observável: uma view que lê
/// `Palette.accent` ou `ThemeStore.shared.pet` é redesenhada quando eles mudam.
/// Só é alterado na main (Ajustes); a leitura de outras threads é inofensiva.
@Observable
public final class ThemeStore: @unchecked Sendable {
    public static let shared = ThemeStore()

    public var accent: AccentTheme {
        didSet { defaults.set(accent.storage, forKey: Self.accentColorKey) }
    }
    public var pet: MascotCharacter {
        didSet { defaults.set(pet.rawValue, forKey: Self.petKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    /// Nome de uma das cinco cores de antes; lido só para manter a escolha de quem atualizou.
    static let accentKey = "appearance.accentTheme"
    static let accentColorKey = "appearance.accentColor"
    static let petKey = "appearance.mascot"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        accent = (defaults.array(forKey: Self.accentColorKey) as? [Double]).flatMap(AccentTheme.init(storage:))
            ?? defaults.string(forKey: Self.accentKey).flatMap { AccentTheme.legacyNames[$0] } ?? .mint
        pet = defaults.string(forKey: Self.petKey).flatMap(MascotCharacter.init(rawValue:)) ?? .nimbo
    }
}
