import SwiftUI

/// Cores do painel, compartilhadas pelo app e pelo mixer.
public enum Palette {
    /// Cor de destaque do tema escolhido (menta por padrão).
    public static var accent: Color { ThemeStore.shared.accent.color }
    public static let card = Color(white: 0.065)
    public static let muted = Color(white: 0.65)
    public static let line = Color(white: 0.14)
}

private struct PanelSurfaceOpacityKey: EnvironmentKey { static let defaultValue = 1.0 }
extension EnvironmentValues {
    /// Opacidade atual do fundo do painel (preferência de Aparência).
    public var panelSurfaceOpacity: Double {
        get { self[PanelSurfaceOpacityKey.self] }
        set { self[PanelSurfaceOpacityKey.self] = newValue }
    }
}

private struct PanelCard: ViewModifier {
    @Environment(\.panelSurfaceOpacity) private var opacity
    let radius: CGFloat
    func body(content: Content) -> some View {
        content.background(Palette.card.opacity(opacity), in: RoundedRectangle(cornerRadius: radius))
    }
}

extension View {
    /// Superfície de cartão que acompanha a opacidade do painel.
    public func panelCard(cornerRadius: CGFloat) -> some View { modifier(PanelCard(radius: cornerRadius)) }
}
