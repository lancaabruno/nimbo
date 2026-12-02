import Foundation
import Observation

@MainActor @Observable
final class AppearanceSettings {
    var expandedOpacity: Double {
        didSet { UserDefaults.standard.set(Self.clamp(expandedOpacity), forKey: "appearance.expandedOpacity") }
    }
    var collapsedOpacity: Double {
        didSet { UserDefaults.standard.set(Self.clamp(collapsedOpacity), forKey: "appearance.collapsedOpacity") }
    }

    init() {
        let defaults = UserDefaults.standard
        expandedOpacity = Self.clamp((defaults.object(forKey: "appearance.expandedOpacity") as? NSNumber)?.doubleValue ?? 1)
        collapsedOpacity = Self.clamp((defaults.object(forKey: "appearance.collapsedOpacity") as? NSNumber)?.doubleValue ?? 1)
    }

    private static func clamp(_ value: Double) -> Double { value.isFinite ? min(1, max(0, value)) : 1 }
    func restore() { expandedOpacity = 1; collapsedOpacity = 1 }
}
