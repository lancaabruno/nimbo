import Foundation
import CoreGraphics
import Testing
@testable import NimboCore

struct FullscreenPolicyTests {
    let display = CGRect(x: 0, y: 0, width: 1512, height: 982)

    @Test func detectsBorderlessFullscreenAndNativeCameraSafeArea() {
        #expect(FullscreenPolicy.coversDisplay(window: display, display: display, safeTop: 32, systemFullscreen: false))
        let native = CGRect(x: 0, y: 32, width: 1512, height: 950)
        #expect(FullscreenPolicy.coversDisplay(window: native, display: display, safeTop: 32, systemFullscreen: true))
        #expect(!FullscreenPolicy.coversDisplay(window: native, display: display, safeTop: 32, systemFullscreen: false))
    }

    @Test func ignoresMaximizedWindowsAndFullscreenOnAnotherDisplay() {
        let maximized = CGRect(x: 0, y: 32, width: 1512, height: 880)
        #expect(!FullscreenPolicy.coversDisplay(window: maximized, display: display, safeTop: 32, systemFullscreen: true))
        let external = CGRect(x: 1512, y: -100, width: 1920, height: 1080)
        #expect(!FullscreenPolicy.coversDisplay(window: external, display: display, safeTop: 32, systemFullscreen: true))
        #expect(FullscreenPolicy.coversDisplay(window: external, display: external, safeTop: 0, systemFullscreen: false))
    }

    @Test func detectsNativeSplitView() {
        let half = CGRect(x: 756, y: 32, width: 756, height: 950)
        #expect(FullscreenPolicy.coversDisplay(window: half, display: display, safeTop: 32, systemFullscreen: true))
        #expect(!FullscreenPolicy.coversDisplay(window: half, display: display, safeTop: 32, systemFullscreen: false))
    }

    @Test func hidesCollapsedButRevealsOnExpansionAndRestoresOutsideFullscreen() {
        #expect(FullscreenPolicy.visibility(isFullscreen: true, revealProgress: 0) == 0)
        #expect(FullscreenPolicy.visibility(isFullscreen: true, revealProgress: 0.5) == 0.5)
        #expect(FullscreenPolicy.visibility(isFullscreen: true, revealProgress: 1) == 1)
        #expect(FullscreenPolicy.visibility(isFullscreen: false, revealProgress: 0) == 1)
    }
}
