import XCTest
@testable import NimboCore

final class NotchPlacementTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)

    private func frame(_ w: CGFloat, _ h: CGFloat, x: Double, top: CGFloat) -> CGRect {
        NotchPlacement.frame(in: screen, width: w, height: h, topOffset: top,
                             collapsedWidth: 160, collapsedHeight: 28, horizontal: x)
    }

    func testDefaultIsTopCenterSixPointsDown() {
        XCTAssertEqual(frame(160, 28, x: 0.5, top: 6), CGRect(x: 880, y: 1080 - 6 - 28, width: 160, height: 34))
        XCTAssertEqual(frame(480, 320, x: 0.5, top: 6), CGRect(x: 720, y: 1080 - 6 - 320, width: 480, height: 326))
    }

    func testZeroTouchesTheTopWithNoBand() {
        XCTAssertEqual(frame(160, 28, x: 0.5, top: 0), CGRect(x: 880, y: 1080 - 28, width: 160, height: 28))
        XCTAssertEqual(NotchPlacement.hoverBand(topOffset: 0), 0)
        XCTAssertEqual(NotchPlacement.hoverBand(topOffset: 3), 3)
        XCTAssertEqual(NotchPlacement.hoverBand(topOffset: 400), 6)
    }

    func testExtremesTouchTheScreenEdges() {
        XCTAssertEqual(frame(160, 28, x: 0, top: 6).minX, 0)
        XCTAssertEqual(frame(160, 28, x: 1, top: 6).maxX, 1920)
        XCTAssertEqual(frame(160, 28, x: 0.5, top: 5000).minY, 0)
    }

    func testOpenPanelIsPushedBackOnScreen() {
        let corner = frame(480, 320, x: 1, top: 5000)
        XCTAssertEqual(corner.maxX, 1920)
        XCTAssertEqual(corner.minY, 0)
        XCTAssertEqual(frame(480, 320, x: 0.25, top: 200).midX, frame(160, 28, x: 0.25, top: 200).midX)
    }

    func testWorksOnSecondaryScreens() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let f = NotchPlacement.frame(in: left, width: 160, height: 28, topOffset: 0,
                                     collapsedWidth: 160, collapsedHeight: 28, horizontal: 0.5)
        XCTAssertEqual(f.midX, -960)
        XCTAssertEqual(f.maxY, 1080)
    }

    func testInvalidValuesFallBackToTheDefault() {
        XCTAssertEqual(NotchPlacement.unit(.nan, fallback: 0.5), 0.5)
        XCTAssertEqual(NotchPlacement.unit(4, fallback: 0.5), 1)
        XCTAssertEqual(NotchPlacement.hoverBand(topOffset: .nan), CGFloat(NotchPlacement.defaultTopOffset))
    }
}
