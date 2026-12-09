import Foundation

/// O que a notch recolhida mostra à direita da câmera quando nada está ao vivo.
public enum CollapsedItem: String, CaseIterable, Identifiable, Sendable {
    case battery, weather, timer, focusMode, date, clock

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .battery: L10n.t("Bateria", "Battery")
        case .weather: L10n.t("Clima", "Weather")
        case .timer: L10n.t("Timer de foco", "Focus timer")
        case .focusMode: L10n.t("Foco do macOS", "macOS Focus")
        case .date: L10n.t("Data", "Date")
        case .clock: L10n.t("Relógio", "Clock")
        }
    }

    /// Largura do conteúdo de um lado da câmera. A notch recolhida já tem lugar para o ícone
    /// da bateria; o resto ela cresce dos dois lados, para a câmera continuar no centro.
    public var contentWidth: CGFloat {
        switch self {
        case .battery: Self.batteryWidth
        case .clock: 40
        case .weather: 50
        case .date: 54
        case .timer: 58
        case .focusMode: 96
        }
    }

    static let batteryWidth: CGFloat = 22
}

/// A escolha do usuário: um item, nada, ou revezar entre os itens marcados.
public enum CollapsedDisplay: Equatable, Hashable, Sendable {
    case nothing
    case item(CollapsedItem)
    case cycle

    public static let `default` = CollapsedDisplay.item(.battery)

    public init(storage: String?) {
        switch storage {
        case "nothing": self = .nothing
        case "cycle": self = .cycle
        default: self = storage.flatMap(CollapsedItem.init(rawValue:)).map(Self.item) ?? .default
        }
    }

    public var storage: String {
        switch self {
        case .nothing: "nothing"
        case .cycle: "cycle"
        case .item(let item): item.rawValue
        }
    }

    /// Os itens que entram na vez, na ordem de exibição. Itens sem dado agora (sem previsão,
    /// sem foco do macOS ligado) ficam de fora até terem o que mostrar.
    public func rotation(cycleItems: Set<CollapsedItem>, available: Set<CollapsedItem>) -> [CollapsedItem] {
        let chosen: [CollapsedItem]
        switch self {
        case .nothing: chosen = []
        case .item(let item): chosen = [item]
        case .cycle: chosen = CollapsedItem.allCases.filter(cycleItems.contains)
        }
        return chosen.filter(available.contains)
    }

    /// O item da vez: troca a cada `interval` segundos, pelo relógio, para todas as telas
    /// mostrarem o mesmo.
    public static func current(of rotation: [CollapsedItem], at date: Date, interval: Double) -> CollapsedItem? {
        guard !rotation.isEmpty else { return nil }
        guard rotation.count > 1, interval > 0 else { return rotation[0] }
        let step = Int((date.timeIntervalSinceReferenceDate / interval).rounded(.down))
        return rotation[((step % rotation.count) + rotation.count) % rotation.count]
    }

    /// Quanto a notch recolhida cresce: pelo item mais largo da vez, para não mudar de
    /// largura a cada troca. Sem nada, fica do tamanho de sempre.
    public static func extraWidth(for rotation: [CollapsedItem]) -> CGFloat {
        let widest = rotation.map(\.contentWidth).max() ?? CollapsedItem.batteryWidth
        return max(0, widest - CollapsedItem.batteryWidth) * 2
    }
}
