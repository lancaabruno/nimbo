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
    /// Liquid Glass sob o painel aberto (macOS 26). A notch recolhida continua preta, colada à câmera.
    var expandedGlass: Bool {
        didSet {
            UserDefaults.standard.set(expandedGlass, forKey: "appearance.expandedGlass")
            // Com o fundo opaco o vidro não aparece: ao ligar, o preto vira uma tinta sobre o vidro.
            if expandedGlass, !oldValue, expandedOpacity > Self.glassTintOpacity { expandedOpacity = Self.glassTintOpacity }
        }
    }

    /// Notch colada à câmera ou ilha flutuante, como a Dynamic Island.
    var notchStyle: NotchStyle {
        didSet {
            UserDefaults.standard.set(notchStyle.rawValue, forKey: "appearance.notchStyle")
            if notchStyle != oldValue { dimensionsChanged?() }
        }
    }

    /// Tamanho da ilha recolhida.
    var islandWidth: Double {
        didSet {
            UserDefaults.standard.set(islandWidth, forKey: "appearance.islandWidth")
            dimensionsChanged?()
        }
    }
    var islandHeight: Double {
        didSet {
            UserDefaults.standard.set(islandHeight, forKey: "appearance.islandHeight")
            dimensionsChanged?()
        }
    }

    /// Posição da ilha na tela: 0 à esquerda/no topo, 1 à direita/embaixo. Padrão: centro do topo.
    var islandHorizontal: Double {
        didSet {
            UserDefaults.standard.set(islandHorizontal, forKey: "appearance.islandHorizontal")
            dimensionsChanged?()
        }
    }
    /// Pontos entre o topo da tela e a ilha. O topo (mínimo) e o padrão são 3 pt.
    var islandTopOffset: Double {
        didSet {
            UserDefaults.standard.set(islandTopOffset, forKey: "appearance.islandTopOffset")
            dimensionsChanged?()
        }
    }
    /// Distância do topo e faixa sensível ao mouse em uso agora (a notch fica colada ao topo).
    var topOffset: CGFloat { notchStyle == .island ? CGFloat(max(NotchPlacement.minTopOffset, islandTopOffset)) : 0 }
    var hoverBand: CGFloat { NotchPlacement.hoverBand(topOffset: topOffset) }

    static let glassTintOpacity = 0.4
    static var supportsGlass: Bool {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { return true }
        #endif
        return false
    }

    init() {
        let defaults = UserDefaults.standard
        expandedWidth = NotchGeometry.clamp((defaults.object(forKey: "appearance.expandedWidth") as? NSNumber)?.doubleValue ?? NotchGeometry.defaultWidth,
                                            to: NotchGeometry.widthRange, fallback: NotchGeometry.defaultWidth)
        expandedHeight = NotchGeometry.clamp((defaults.object(forKey: "appearance.expandedHeight") as? NSNumber)?.doubleValue ?? NotchGeometry.defaultHeight,
                                             to: NotchGeometry.heightRange, fallback: NotchGeometry.defaultHeight)
        expandedOpacity = Self.clamp((defaults.object(forKey: "appearance.expandedOpacity") as? NSNumber)?.doubleValue ?? 1)
        collapsedOpacity = Self.clamp((defaults.object(forKey: "appearance.collapsedOpacity") as? NSNumber)?.doubleValue ?? 1)
        expandedGlass = defaults.bool(forKey: "appearance.expandedGlass")
        islandWidth = NotchGeometry.clamp((defaults.object(forKey: "appearance.islandWidth") as? NSNumber)?.doubleValue ?? NotchGeometry.defaultIslandWidth,
                                          to: NotchGeometry.islandWidthRange, fallback: NotchGeometry.defaultIslandWidth)
        islandHeight = NotchGeometry.clamp((defaults.object(forKey: "appearance.islandHeight") as? NSNumber)?.doubleValue ?? NotchGeometry.defaultIslandHeight,
                                           to: NotchGeometry.islandHeightRange, fallback: NotchGeometry.defaultIslandHeight)
        islandHorizontal = NotchPlacement.unit((defaults.object(forKey: "appearance.islandHorizontal") as? NSNumber)?.doubleValue
                                               ?? NotchPlacement.defaultHorizontal, fallback: NotchPlacement.defaultHorizontal)
        let offset = (defaults.object(forKey: "appearance.islandTopOffset") as? NSNumber)?.doubleValue ?? NotchPlacement.defaultTopOffset
        islandTopOffset = offset.isFinite ? max(NotchPlacement.minTopOffset, offset) : NotchPlacement.defaultTopOffset
        notchStyle = defaults.string(forKey: "appearance.notchStyle").flatMap(NotchStyle.init(rawValue:)) ?? .notch
    }

    private static func clamp(_ value: Double) -> Double { value.isFinite ? min(1, max(0, value)) : 1 }
    func restoreDimensions() {
        expandedWidth = NotchGeometry.defaultWidth
        expandedHeight = NotchGeometry.defaultHeight
    }
    func restoreIslandSize() {
        islandWidth = NotchGeometry.defaultIslandWidth
        islandHeight = NotchGeometry.defaultIslandHeight
    }
    func restoreIslandPosition() {
        islandHorizontal = NotchPlacement.defaultHorizontal
        islandTopOffset = NotchPlacement.defaultTopOffset
    }
    func restore() {
        notchStyle = .notch
        restoreIslandSize()
        restoreIslandPosition()
        expandedGlass = false
        expandedOpacity = 1
        collapsedOpacity = 1
        restoreDimensions()
    }
}
