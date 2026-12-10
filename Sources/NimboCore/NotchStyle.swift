import Foundation

/// Silhueta do Nimbo: colada à câmera (notch) ou uma ilha flutuante logo abaixo do topo,
/// como a Dynamic Island do iPhone.
public enum NotchStyle: String, CaseIterable, Sendable {
    case notch
    case island

    /// Raio dos cantos das janelas do macOS, desenhados como cantos contínuos (squircle).
    /// Medido em `NSWindow`: 16 pt no macOS 26 e 27; 10 pt até o macOS 15.
    public static var windowCornerRadius: CGFloat {
        if #available(macOS 26, *) { return 16 }
        return 10
    }

    /// Raio dos cantos da ilha: cápsula recolhida e, conforme abre, o raio das janelas do macOS.
    /// `progress` é a revelação do painel (0 recolhida, 1 aberta).
    public static func islandCornerRadius(width: CGFloat, height: CGFloat, progress: Double,
                                          windowRadius: CGFloat = windowCornerRadius) -> CGFloat {
        let p = CGFloat(min(1, max(0, progress)))
        let capsule = height / 2
        return max(0, min(capsule, width / 2, capsule + (windowRadius - capsule) * p))
    }

    /// Raio dos cantos de baixo da notch: o das janelas do macOS, sem passar da metade da altura.
    public static func notchCornerRadius(height: CGFloat, windowRadius: CGFloat = windowCornerRadius) -> CGFloat {
        max(0, min(windowRadius, height * 0.48))
    }

    /// Molas da largura e da altura. A ilha usa uma mola mais viva (≈ 7% de overshoot), com a
    /// largura um pouco mais rápida que a altura, para o "estica e assenta" da Dynamic Island.
    public var springs: (width: (damping: Double, frequency: Double), height: (damping: Double, frequency: Double)) {
        switch self {
        case .notch: return ((12.5, 11), (12, 10))
        case .island: return ((10.5, 13), (10, 12))
        }
    }

    /// Quanto a ilha pode passar do tamanho recolhido ao fechar (o leve "aperto" antes de assentar).
    /// A notch não passa: encolher além dela mostraria a câmera.
    public var collapseUndershoot: CGFloat { self == .island ? 0.94 : 1 }
}
