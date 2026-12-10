import SwiftUI
import NimboCore

/// Como a página nova entra. Entre abas, desliza na direção da aba escolhida; a partir do
/// Resumo, nasce do widget tocado e cresce até ocupar o painel (e volta para ele no caminho
/// de volta).
enum TabTransition: Equatable {
    case none
    case slide(forward: Bool)
    /// `origin`: o widget, no espaço da página. `anchor`: o centro dele, em fração da página.
    case zoomIn(origin: CGRect, anchor: UnitPoint)
    case zoomOut(origin: CGRect, anchor: UnitPoint)
}

/// Nome do espaço de coordenadas da página, usado para medir os widgets do Resumo.
let tabPageSpace = "nimbo.tabPage"

extension TabTransition {
    func transition(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity }
        switch self {
        case .none:
            return .identity
        case .slide(let forward):
            let distance: CGFloat = forward ? 28 : -28
            return .asymmetric(
                insertion: .offset(x: distance).combined(with: .opacity),
                removal: .offset(x: -distance).combined(with: .opacity))
        case .zoomIn(let origin, let anchor):
            // A página cresce a partir do widget; o Resumo avança na direção dele e some.
            return .asymmetric(
                insertion: .modifier(active: ZoomFromRect(origin: origin, progress: 0),
                                     identity: ZoomFromRect(origin: origin, progress: 1)),
                removal: .scale(scale: 1.12, anchor: anchor).combined(with: .opacity))
        case .zoomOut(let origin, let anchor):
            // O caminho inverso: a página encolhe de volta para o widget e o Resumo reaparece.
            return .asymmetric(
                insertion: .scale(scale: 1.12, anchor: anchor).combined(with: .opacity),
                removal: .modifier(active: ZoomFromRect(origin: origin, progress: 0),
                                   identity: ZoomFromRect(origin: origin, progress: 1)))
        }
    }
}

/// Encaixa a página no retângulo do widget (progress 0) ou no painel inteiro (progress 1),
/// arredondando os cantos como o cartão do widget enquanto é pequena.
struct ZoomFromRect: ViewModifier, Animatable {
    var origin: CGRect
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let p = progress
        let origin = origin
        content
            // Cantos de 16 pt na escala do widget (a página está reduzida a ~45% no começo).
            .clipShape(RoundedRectangle(cornerRadius: 36 * (1 - p), style: .continuous))
            .visualEffect { view, proxy in
                let size = proxy.size
                let sx = Self.lerp(origin.width / max(1, size.width), 1, p)
                let sy = Self.lerp(origin.height / max(1, size.height), 1, p)
                return view
                    .scaleEffect(x: sx, y: sy, anchor: .topLeading)
                    .offset(x: origin.minX * (1 - p), y: origin.minY * (1 - p))
            }
            // O conteúdo aparece logo no começo, para o widget "virar" a página.
            .opacity(min(1, p * 2.5))
    }

    private static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * t }
}

@MainActor
extension AppModel {
    /// Mola das trocas de aba: rápida e com um leve assentar, como o resto da notch.
    static let tabAnimation = Animation.spring(response: 0.42, dampingFraction: 0.86)

    /// Troca de aba animada. A transição é definida antes, num passo à parte: a página que sai
    /// precisa redesenhar com ela para usá-la na saída.
    func select(_ newTab: NotchTab, zoomFrom origin: CGRect? = nil, anchor: UnitPoint = .center) {
        guard newTab != tab else { return }
        let order = visibleTabs
        let forward = (order.firstIndex(of: newTab) ?? 0) >= (order.firstIndex(of: tab) ?? 0)
        if let origin {
            tabTransition = .zoomIn(origin: origin, anchor: anchor)
        } else if newTab == .overview, let widget = overviewWidgetFrames[tab], overviewSize.width > 0 {
            tabTransition = .zoomOut(origin: widget, anchor: UnitPoint(x: widget.midX / overviewSize.width,
                                                                       y: widget.midY / overviewSize.height))
        } else {
            tabTransition = .slide(forward: forward)
        }
        Task { @MainActor in
            withAnimation(Self.tabAnimation) { self.tab = newTab }
        }
    }
}
