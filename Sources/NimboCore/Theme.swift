import Foundation
import Observation
import SwiftUI

/// Cor de destaque do Nimbo. Os temas mudam só a cor: o fundo preto, o texto e os estados
/// de aviso (laranja, vermelho de pico) continuam iguais. Todas são claras o bastante para
/// texto preto por cima (botões em cápsula) e para aparecer sobre o preto da notch.
public enum AccentTheme: String, CaseIterable, Identifiable, Sendable {
    case mint, red, ocean, cherry, purple
    public var id: String { rawValue }

    public var rgb: (r: Double, g: Double, b: Double) {
        switch self {
        case .mint: (0.65, 0.94, 0.77)
        case .red: (1.0, 0.3, 0.3)
        case .ocean: (0.16, 0.56, 1.0)
        case .cherry: (1.0, 0.52, 0.72)
        case .purple: (0.62, 0.46, 1.0)
        }
    }

    public var name: String {
        switch self {
        case .mint: L10n.t("Menta", "Mint")
        case .red: L10n.t("Vermelho", "Red")
        case .ocean: L10n.t("Azul oceano", "Ocean Blue")
        case .cherry: L10n.t("Rosa cereja", "Cherry Pink")
        case .purple: L10n.t("Roxo profundo", "Deep Purple")
        }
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
    case nimbo, bittie, blake
    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .nimbo: "Nimbo"
        case .bittie: "Bittie"
        case .blake: "Blake"
        }
    }
    public var summary: String {
        switch self {
        case .nimbo: L10n.t("Uma nuvem pequena", "A little cloud")
        case .bittie: L10n.t("Um bichinho de 8 bits", "A little 8-bit critter")
        case .blake: L10n.t("Um robô calmo e sério", "A calm, serious robot")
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
        didSet { defaults.set(accent.rawValue, forKey: Self.accentKey) }
    }
    public var pet: MascotCharacter {
        didSet { defaults.set(pet.rawValue, forKey: Self.petKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    static let accentKey = "appearance.accentTheme"
    static let petKey = "appearance.mascot"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        accent = defaults.string(forKey: Self.accentKey).flatMap(AccentTheme.init(rawValue:)) ?? .mint
        pet = defaults.string(forKey: Self.petKey).flatMap(MascotCharacter.init(rawValue:)) ?? .nimbo
    }
}
