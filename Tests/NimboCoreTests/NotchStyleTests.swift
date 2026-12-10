import XCTest
@testable import NimboCore

final class NotchStyleTests: XCTestCase {
    func testOnlyTheIslandMayUndershoot() {
        XCTAssertEqual(NotchStyle.notch.collapseUndershoot, 1)
        XCTAssertLessThan(NotchStyle.island.collapseUndershoot, 1)
    }

    func testIslandIsACapsuleCollapsedAndUsesTheWindowRadiusOpen() {
        // Even a tall island (40 pt) is a capsule while collapsed.
        XCTAssertEqual(NotchStyle.islandCornerRadius(width: 160, height: 40, progress: 0, windowRadius: 16), 20)
        XCTAssertEqual(NotchStyle.islandCornerRadius(width: 480, height: 320, progress: 1, windowRadius: 16), 16)
        XCTAssertEqual(NotchStyle.islandCornerRadius(width: 480, height: 320, progress: 1, windowRadius: 10), 10)
    }

    func testIslandRadiusMovesSmoothlyWhileOpening() {
        let half = NotchStyle.islandCornerRadius(width: 300, height: 100, progress: 0.5, windowRadius: 16)
        XCTAssertEqual(half, 33) // halfway between the 50 pt capsule and the 16 pt window radius
    }

    func testNotchBottomCornersMatchTheWindowRadius() {
        XCTAssertEqual(NotchStyle.notchCornerRadius(height: 320, windowRadius: 16), 16)
        XCTAssertEqual(NotchStyle.notchCornerRadius(height: 20, windowRadius: 16), 9.6, accuracy: 0.001)
    }

    func testIslandSpringIsLivelierThanTheNotch() {
        // Overshoot ≈ exp(-damping·π/frequency): the island overshoots more, but stays under 10%.
        func overshoot(_ s: (damping: Double, frequency: Double)) -> Double { exp(-s.damping * .pi / s.frequency) }
        let notch = overshoot(NotchStyle.notch.springs.height)
        let island = overshoot(NotchStyle.island.springs.height)
        XCTAssertGreaterThan(island, notch)
        XCTAssertLessThan(island, 0.1)
    }

    func testIslandUsesItsOwnSizeOnScreensWithoutACamera() {
        let g = NotchGeometry(screenWidth: 1920, cameraWidth: 0, cameraHeight: 0, island: (150, 26, 6))
        XCTAssertEqual(g.collapsedWidth, 150)
        XCTAssertEqual(g.headerHeight, 26)
    }

    func testIslandSizeIsClampedToItsRange() {
        let g = NotchGeometry(screenWidth: 1920, cameraWidth: 0, cameraHeight: 0, island: (10, 400, 6))
        XCTAssertEqual(g.collapsedWidth, CGFloat(NotchGeometry.islandWidthRange.lowerBound))
        XCTAssertEqual(g.headerHeight, CGFloat(NotchGeometry.islandHeightRange.upperBound))
    }

    func testIslandStillCoversTheCamera() {
        let g = NotchGeometry(screenWidth: 1512, cameraWidth: 185, cameraHeight: 32, island: (110, 24, 6))
        XCTAssertGreaterThanOrEqual(g.collapsedWidth, 185 + 88)
        XCTAssertGreaterThanOrEqual(g.headerHeight + 6, 32)
    }

    func testIslandGrowsToFitItsContentSymmetrically() {
        let g = NotchGeometry(screenWidth: 1920, cameraWidth: 0, cameraHeight: 0, island: (90, 28, 3))
        // Small content: the chosen width is the minimum.
        XCTAssertEqual(g.islandWidth(leading: 22, trailing: 22), 90)
        // A wider right side (e.g. a timer) grows both sides, keeping the center in the middle.
        XCTAssertEqual(g.islandWidth(leading: 22, trailing: 60), 10 + 120 + 28)
        // Never wider than the open panel.
        XCTAssertEqual(g.islandWidth(leading: 22, trailing: 900), g.expandedWidth)
    }

    func testIslandContentWidthGoesAroundTheCamera() {
        let g = NotchGeometry(screenWidth: 1512, cameraWidth: 185, cameraHeight: 32, island: (80, 28, 3))
        XCTAssertEqual(g.islandWidth(leading: 22, trailing: 50), max(g.collapsedWidth, 185 + 100 + 28))
    }

    func testNotchKeepsItsSizeWithoutIsland() {
        let g = NotchGeometry(screenWidth: 1920, cameraWidth: 0, cameraHeight: 0)
        XCTAssertEqual(g.collapsedWidth, 230)
        XCTAssertEqual(g.headerHeight, 32)
    }
}
