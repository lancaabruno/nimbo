import Foundation
import CoreGraphics

public enum FullscreenPolicy {
    /// Window Server coordinates: origin at the upper-left of the primary display.
    public static func coversDisplay(window: CGRect, display: CGRect, safeTop: CGFloat,
                                      systemFullscreen: Bool) -> Bool {
        guard !window.isEmpty, !display.isEmpty else { return false }
        let tolerance: CGFloat = 2
        let sameWidth = abs(window.minX - display.minX) <= tolerance && abs(window.maxX - display.maxX) <= tolerance
        let sameBottom = abs(window.maxY - display.maxY) <= tolerance
        if sameWidth && sameBottom && abs(window.minY - display.minY) <= tolerance { return true }

        // Native full-screen windows can start below the camera housing. Split View
        // occupies a full-screen Space with two windows rather than one full-width window.
        guard systemFullscreen, sameBottom,
              abs(window.minY - (display.minY + safeTop)) <= tolerance else { return false }
        return window.minX >= display.minX - tolerance && window.maxX <= display.maxX + tolerance
            && window.width >= display.width * 0.2
    }

    public static func visibility(isFullscreen: Bool, revealProgress: Double) -> Double {
        isFullscreen ? min(1, max(0, revealProgress)) : 1
    }
}
