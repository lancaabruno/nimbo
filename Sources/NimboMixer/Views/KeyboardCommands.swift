import SwiftUI

/// Teclas do popover: ↑/↓ andam entre os apps; ←/→ mudam o volume em 5%;
/// M liga/desliga o mudo; 0 volta para 100%.
enum RowCommand: Equatable {
    case step(Int)
    case toggleMute
    case reset

    static func command(for key: KeyEquivalent, characters: String) -> RowCommand? {
        switch key {
        case .leftArrow: return .step(-1)
        case .rightArrow: return .step(1)
        default: break
        }
        switch characters.lowercased() {
        case "m": return .toggleMute
        case "0": return .reset
        default: return nil
        }
    }

    /// Próximo app focado ao apertar ↑ (−1) ou ↓ (+1). Sem foco, começa pelo primeiro (ou último).
    static func moveFocus(from current: String?, in ids: [String], direction: Int) -> String? {
        guard !ids.isEmpty else { return nil }
        guard let current, let index = ids.firstIndex(of: current) else {
            return direction >= 0 ? ids.first : ids.last
        }
        let next = min(max(index + direction, 0), ids.count - 1)
        return ids[next]
    }
}
