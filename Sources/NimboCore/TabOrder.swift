import Foundation

/// Ordem das abas escolhida pelo usuário, guardada pelos nomes salvos (rawValue).
public enum TabOrder {
    /// A ordem salva, sem nomes que não existem mais nem repetidos; abas novas entram na posição
    /// padrão delas, logo depois da vizinha que as precede.
    public static func resolve(saved: [String], all: [String]) -> [String] {
        var order: [String] = []
        for name in saved where all.contains(name) && !order.contains(name) { order.append(name) }
        for (index, name) in all.enumerated() where !order.contains(name) {
            let previous = all[..<index].last { order.contains($0) }
            let position = previous.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
            order.insert(name, at: position)
        }
        return order
    }

    /// Move um item uma posição para cima (-1) ou para baixo (+1).
    public static func move(_ name: String, by offset: Int, in order: [String]) -> [String] {
        guard let index = order.firstIndex(of: name) else { return order }
        let target = index + offset
        guard order.indices.contains(target) else { return order }
        var result = order
        result.swapAt(index, target)
        return result
    }
}
