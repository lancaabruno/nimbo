import Foundation
import Testing
@testable import NimboCore

struct PanelSizeTests {
    @Test func configuredDimensionsDoNotChangeTheCollapsedNotch() {
        let small = NotchGeometry(screenWidth: 1512, cameraWidth: 180, cameraHeight: 32,
                                  expandedWidth: 400, expandedHeight: 280)
        let large = NotchGeometry(screenWidth: 1512, cameraWidth: 180, cameraHeight: 32,
                                  expandedWidth: 720, expandedHeight: 520)
        #expect(small.expandedWidth == 400 && small.expandedHeight == 280)
        #expect(large.expandedWidth == 720 && large.expandedHeight == 520)
        #expect(small.collapsedWidth == large.collapsedWidth)
        #expect(small.headerHeight == large.headerHeight)
    }

    @Test func dimensionsStayOnScreenAndRecoverInvalidPreferences() {
        let limited = NotchGeometry(screenWidth: 640, cameraWidth: 180, cameraHeight: 32,
                                    screenHeight: 480, expandedWidth: 900, expandedHeight: 900)
        #expect(limited.expandedWidth == 616)
        #expect(limited.expandedHeight == 456)
        let invalid = NotchGeometry(screenWidth: 1512, cameraWidth: 180, cameraHeight: 32,
                                    expandedWidth: .nan, expandedHeight: -.infinity)
        #expect(invalid.expandedWidth == 480 && invalid.expandedHeight == 320)
    }
}
