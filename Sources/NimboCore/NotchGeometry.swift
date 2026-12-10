import Foundation

public struct NotchGeometry: Equatable, Sendable {
    public static let defaultWidth = 480.0
    public static let defaultHeight = 320.0
    public static let widthRange = 400.0...720.0
    public static let heightRange = 280.0...520.0
    /// Ilha recolhida (Dynamic Island): bem menor que a notch, ajustável em Aparência.
    public static let defaultIslandWidth = 160.0
    public static let defaultIslandHeight = 28.0
    public static let islandWidthRange = 80.0...280.0
    public static let islandHeightRange = 24.0...40.0
    /// Margem lateral do conteúdo na ilha recolhida (a notch usa 22).
    public static let islandHorizontalPadding = 14.0
    /// Respiro entre os dois lados do conteúdo quando não há câmera no meio.
    public static let islandCenterGap = 10.0

    /// Largura da ilha recolhida para caber o conteúdo medido dos dois lados. Os lados ficam
    /// simétricos, para a câmera (ou o centro) continuar no meio; o tamanho escolhido é o mínimo.
    public func islandWidth(leading: CGFloat, trailing: CGFloat) -> CGFloat {
        let side = max(0, leading, trailing)
        let middle = cameraWidth > 0 ? cameraWidth : CGFloat(Self.islandCenterGap)
        let content = (middle + side * 2 + CGFloat(Self.islandHorizontalPadding) * 2).rounded(.up)
        return min(expandedWidth, max(collapsedWidth, content))
    }
    public let cameraWidth: CGFloat
    public let headerHeight: CGFloat
    public let collapsedWidth: CGFloat
    public let expandedWidth: CGFloat
    public let expandedHeight: CGFloat
    public var bodyHeight: CGFloat { expandedHeight - headerHeight }

    public init(screenWidth: CGFloat, cameraWidth: CGFloat, cameraHeight: CGFloat,
                screenHeight: CGFloat = 900,
                expandedWidth: CGFloat = CGFloat(NotchGeometry.defaultWidth),
                expandedHeight: CGFloat = CGFloat(NotchGeometry.defaultHeight),
                island: (width: CGFloat, height: CGFloat, topOffset: CGFloat)? = nil) {
        self.cameraWidth = max(0, cameraWidth)
        if let island {
            // A ilha cobre a câmera (quando há uma) e ainda deixa lugar para o conteúdo dos dois lados.
            let width = Self.clamp(Double(island.width), to: Self.islandWidthRange, fallback: Self.defaultIslandWidth)
            let height = Self.clamp(Double(island.height), to: Self.islandHeightRange, fallback: Self.defaultIslandHeight)
            let cameraBottom = cameraHeight > 0 ? cameraHeight + 3 - max(0, island.topOffset) : 0
            headerHeight = max(CGFloat(height), cameraBottom)
            let content = cameraWidth > 0 ? cameraWidth + 88 : 0
            collapsedWidth = min(screenWidth, max(CGFloat(width), content))
        } else {
            headerHeight = max(32, cameraHeight + 3)
            collapsedWidth = min(screenWidth, max(230, cameraWidth + 104))
        }
        let width = Self.clamp(Double(expandedWidth), to: Self.widthRange, fallback: Self.defaultWidth)
        let height = Self.clamp(Double(expandedHeight), to: Self.heightRange, fallback: Self.defaultHeight)
        self.expandedWidth = min(screenWidth, max(collapsedWidth, min(width, screenWidth - 24)))
        self.expandedHeight = max(headerHeight, min(height, screenHeight - 24))
    }

    public static func clamp(_ value: Double, to range: ClosedRange<Double>, fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }
}
