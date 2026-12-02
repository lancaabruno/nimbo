import Foundation
import Observation
import NimboCore

@MainActor @Observable
final class AppearanceSettings {
    @ObservationIgnored var dimensionsChanged: (() -> Void)?
    var expandedWidth: Double {
        didSet {
            UserDefaults.standard.set(expandedWidth, forKey: "appearance.expandedWidth")
            dimensionsChanged?()
        }
    }
    var expandedHeight: Double {
        didSet {
            UserDefaults.standard.set(expandedHeight, forKey: "appearance.expandedHeight")
            dimensionsChanged?()
        }
    }
    var expandedOpacity: Double {
        didSet { UserDefaults.standard.set(Self.clamp(expandedOpacity), forKey: "appearance.expandedOpacity") }
    }
    var collapsedOpacity: Double {
        didSet { UserDefaults.standard.set(Self.clamp(collapsedOpacity), forKey: "appearance.collapsedOpacity") }
    }

    init() {
        let defaults = UserDefaults.standard
        expandedWidth = NotchGeometry.clamp((defaults.object(forKey: "appearance.expandedWidth") as? NSNumber)?.doubleValue ?? NotchGeometry.defaultWidth,
                                            to: NotchGeometry.widthRange, fallback: NotchGeometry.defaultWidth)
        expandedHeight = NotchGeometry.clamp((defaults.object(forKey: "appearance.expandedHeight") as? NSNumber)?.doubleValue ?? NotchGeometry.defaultHeight,
                                             to: NotchGeometry.heightRange, fallback: NotchGeometry.defaultHeight)
        expandedOpacity = Self.clamp((defaults.object(forKey: "appearance.expandedOpacity") as? NSNumber)?.doubleValue ?? 1)
        collapsedOpacity = Self.clamp((defaults.object(forKey: "appearance.collapsedOpacity") as? NSNumber)?.doubleValue ?? 1)
    }

    private static func clamp(_ value: Double) -> Double { value.isFinite ? min(1, max(0, value)) : 1 }
    func restoreDimensions() {
        expandedWidth = NotchGeometry.defaultWidth
        expandedHeight = NotchGeometry.defaultHeight
    }
    func restore() {
        expandedOpacity = 1
        collapsedOpacity = 1
        restoreDimensions()
    }
}
