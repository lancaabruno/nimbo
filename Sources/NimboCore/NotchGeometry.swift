import Foundation

public struct NotchGeometry: Equatable, Sendable {
    public static let defaultWidth = 480.0
    public static let defaultHeight = 320.0
    public static let widthRange = 400.0...720.0
    public static let heightRange = 280.0...520.0
    public let cameraWidth: CGFloat
    public let headerHeight: CGFloat
    public let collapsedWidth: CGFloat
    public let expandedWidth: CGFloat
    public let expandedHeight: CGFloat
    public var bodyHeight: CGFloat { expandedHeight - headerHeight }

    public init(screenWidth: CGFloat, cameraWidth: CGFloat, cameraHeight: CGFloat,
                screenHeight: CGFloat = 900,
                expandedWidth: CGFloat = CGFloat(NotchGeometry.defaultWidth),
                expandedHeight: CGFloat = CGFloat(NotchGeometry.defaultHeight)) {
        self.cameraWidth = max(0, cameraWidth)
        headerHeight = max(32, cameraHeight + 3)
        collapsedWidth = min(screenWidth, max(230, cameraWidth + 104))
        let width = Self.clamp(Double(expandedWidth), to: Self.widthRange, fallback: Self.defaultWidth)
        let height = Self.clamp(Double(expandedHeight), to: Self.heightRange, fallback: Self.defaultHeight)
        self.expandedWidth = min(screenWidth, max(collapsedWidth, min(width, screenWidth - 24)))
        self.expandedHeight = max(headerHeight, min(height, screenHeight - 24))
    }

    public static func clamp(_ value: Double, to range: ClosedRange<Double>, fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }
}
