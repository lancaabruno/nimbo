import Foundation

/// Onde a janela do Nimbo fica na tela. A notch fica sempre no centro do topo, colada à câmera;
/// a ilha pode ir para qualquer ponto, escolhido em Aparência.
public enum NotchPlacement {
    public static let defaultHorizontal = 0.5
    /// Distância entre o topo da tela e a ilha, em pontos: 3 pt é o "topo" da ilha (o mais alto
    /// que ela vai) e também o padrão.
    public static let minTopOffset = 3.0
    public static let defaultTopOffset = minTopOffset
    /// Faixa transparente acima da ilha que ainda abre o Nimbo com o mouse (até 6 pt).
    public static let maxHoverBand: CGFloat = 6

    /// Faixa sensível ao mouse acima da ilha: o vão até o topo, no máximo 6 pt. Colada ao topo, zero.
    public static func hoverBand(topOffset: CGFloat) -> CGFloat {
        max(0, min(topOffset.isFinite ? topOffset : CGFloat(defaultTopOffset), maxHoverBand))
    }

    /// Moldura da janela (em coordenadas da tela, origem embaixo), já com a faixa acima da ilha.
    /// - `horizontal`: 0 encosta a ilha recolhida à esquerda, 0,5 centraliza, 1 encosta à direita.
    /// - `topOffset`: pontos entre o topo da tela e a ilha; 0 encosta no topo. Limitado para a
    ///   ilha recolhida caber na tela.
    /// A ilha recolhida define o ponto; aberta, o painel cresce a partir dele e é empurrado para
    /// dentro da tela quando não cabe.
    public static func frame(in screen: CGRect, width: CGFloat, height: CGFloat, topOffset: CGFloat,
                             collapsedWidth: CGFloat, collapsedHeight: CGFloat,
                             horizontal: Double) -> CGRect {
        let fx = CGFloat(unit(horizontal, fallback: defaultHorizontal))
        let centerX = screen.minX + collapsedWidth / 2 + max(0, screen.width - collapsedWidth) * fx
        let x = max(screen.minX, min(centerX - width / 2, screen.maxX - width))
        let requested = topOffset.isFinite ? topOffset : CGFloat(defaultTopOffset)
        let offset = max(0, min(requested, screen.height - collapsedHeight))
        let band = hoverBand(topOffset: topOffset)
        let islandTop = max(screen.maxY - offset, screen.minY + height)
        return CGRect(x: x, y: islandTop - height, width: width, height: height + band)
    }

    public static func unit(_ value: Double, fallback: Double) -> Double {
        value.isFinite ? min(1, max(0, value)) : fallback
    }
}
