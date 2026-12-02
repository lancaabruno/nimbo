import Foundation

public struct NotchGeometry: Equatable, Sendable {
    public let cameraWidth: CGFloat
    public let headerHeight: CGFloat
    public let collapsedWidth: CGFloat
    public let expandedWidth: CGFloat
    public let expandedHeight: CGFloat

    public init(screenWidth: CGFloat, cameraWidth: CGFloat, cameraHeight: CGFloat) {
        self.cameraWidth = max(0, cameraWidth)
        headerHeight = max(32, cameraHeight + 3)
        collapsedWidth = min(screenWidth, max(230, cameraWidth + 104))
        expandedWidth = min(560, max(0, screenWidth - 24))
        expandedHeight = headerHeight + 324
    }
}
