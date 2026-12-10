import CoreGraphics
import Foundation

/// Widgets que podem ficar no Resumo. O rawValue é salvo nas preferências.
public enum OverviewWidgetKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case weather, calendar, agents, music, notes, focus
    public var id: String { rawValue }

    /// Tamanho com que o widget entra ao ser adicionado.
    public var defaultSpan: WidgetSpan {
        switch self {
        case .weather, .agents, .focus: .small
        case .calendar, .music, .notes: .wide
        }
    }
}

/// Quantas colunas e linhas da grade o widget ocupa.
public struct WidgetSpan: Codable, Hashable, Sendable {
    public var columns: Int
    public var rows: Int

    public init(columns: Int, rows: Int) {
        self.columns = columns
        self.rows = rows
    }

    public static let small = WidgetSpan(columns: 1, rows: 1)
    public static let wide = WidgetSpan(columns: 2, rows: 1)
    public static let large = WidgetSpan(columns: 2, rows: 2)
    public static let extraWide = WidgetSpan(columns: 4, rows: 1)
    public static let extraLarge = WidgetSpan(columns: 4, rows: 2)
    /// Tamanhos prontos do menu de contexto, do menor ao maior.
    public static let presets: [WidgetSpan] = [.small, .wide, .large, .extraWide, .extraLarge]
}

public struct OverviewWidget: Codable, Hashable, Sendable, Identifiable {
    public var kind: OverviewWidgetKind
    public var span: WidgetSpan
    public var id: OverviewWidgetKind { kind }

    public init(_ kind: OverviewWidgetKind, _ span: WidgetSpan) {
        self.kind = kind
        self.span = span
    }
}

/// Onde um widget caiu na grade.
public struct WidgetPlacement: Equatable, Sendable {
    public let kind: OverviewWidgetKind
    public let column: Int
    public let row: Int
    public let span: WidgetSpan
}

/// Resultado do encaixe: posições e quantas linhas a grade usa.
public struct OverviewGridLayout: Equatable, Sendable {
    public let placements: [WidgetPlacement]
    public let columns: Int
    public let rows: Int

    /// Retângulo de cada widget numa área que a grade preenche inteira: as linhas dividem a
    /// altura disponível, então nada precisa rolar.
    public func frames(in size: CGSize, spacing: CGFloat) -> [OverviewWidgetKind: CGRect] {
        let cell = cellSize(in: size, spacing: spacing)
        var frames: [OverviewWidgetKind: CGRect] = [:]
        for placement in placements {
            frames[placement.kind] = CGRect(
                x: CGFloat(placement.column) * (cell.width + spacing),
                y: CGFloat(placement.row) * (cell.height + spacing),
                width: CGFloat(placement.span.columns) * cell.width + CGFloat(placement.span.columns - 1) * spacing,
                height: CGFloat(placement.span.rows) * cell.height + CGFloat(placement.span.rows - 1) * spacing)
        }
        return frames
    }

    public func cellSize(in size: CGSize, spacing: CGFloat) -> CGSize {
        let rows = max(1, rows)
        return CGSize(width: max(0, (size.width - CGFloat(columns - 1) * spacing) / CGFloat(columns)),
                      height: max(0, (size.height - CGFloat(rows - 1) * spacing) / CGFloat(rows)))
    }

    /// Células sem widget, para mostrar onde dá para soltar.
    public var emptyCells: [(column: Int, row: Int)] {
        var used = Set<Int>()
        for p in placements {
            for r in p.row..<(p.row + p.span.rows) {
                for c in p.column..<(p.column + p.span.columns) { used.insert(r * columns + c) }
            }
        }
        return (0..<(rows * columns)).filter { !used.contains($0) }.map { ($0 % columns, $0 / columns) }
    }
}

/// Grade do Resumo: os widgets seguem uma ordem e cada um ocupa algumas colunas e linhas. O
/// encaixe é denso (cada widget vai para o primeiro lugar livre, de cima para baixo), então
/// mover é trocar a ordem e redimensionar é trocar o tamanho.
public enum OverviewGrid {
    public static let columns = 4
    /// Mais linhas que isso deixariam cada uma baixa demais para qualquer conteúdo.
    public static let rowLimit = 4
    /// Altura mínima de uma linha ao escolher quantas cabem.
    public static let minRowHeight: CGFloat = 56

    /// Calendário e clima no alto, mascote ao lado; música e notas embaixo, como antes.
    public static let defaultWidgets: [OverviewWidget] = [
        OverviewWidget(.calendar, .wide),
        OverviewWidget(.weather, .small),
        OverviewWidget(.agents, .small),
        OverviewWidget(.music, .wide),
        OverviewWidget(.notes, .wide),
    ]

    /// Quantas linhas cabem na altura com pelo menos `minRowHeight` cada (de 2 a `rowLimit`).
    public static func maxRows(forHeight height: CGFloat, spacing: CGFloat) -> Int {
        guard height.isFinite, height > 0 else { return 2 }
        let fitting = Int(((height + spacing) / (minRowHeight + spacing)).rounded(.down))
        return min(rowLimit, max(2, fitting))
    }

    public static func clamp(_ span: WidgetSpan, maxRows: Int = rowLimit) -> WidgetSpan {
        WidgetSpan(columns: min(columns, max(1, span.columns)), rows: min(max(1, maxRows), max(1, span.rows)))
    }

    /// Encaixa os widgets na ordem, cada um no primeiro lugar livre.
    public static func pack(_ widgets: [OverviewWidget]) -> OverviewGridLayout {
        var occupied: [[Bool]] = []
        var placements: [WidgetPlacement] = []
        func free(_ row: Int, _ column: Int, _ span: WidgetSpan) -> Bool {
            for r in row..<(row + span.rows) where r < occupied.count {
                for c in column..<(column + span.columns) where occupied[r][c] { return false }
            }
            return true
        }
        for widget in widgets {
            let span = clamp(widget.span)
            var row = 0
            search: while true {
                for column in 0...(columns - span.columns) where free(row, column, span) {
                    while occupied.count < row + span.rows { occupied.append(Array(repeating: false, count: columns)) }
                    for r in row..<(row + span.rows) {
                        for c in column..<(column + span.columns) { occupied[r][c] = true }
                    }
                    placements.append(WidgetPlacement(kind: widget.kind, column: column, row: row, span: span))
                    break search
                }
                row += 1
            }
        }
        return OverviewGridLayout(placements: placements, columns: columns, rows: occupied.count)
    }

    /// Sem repetidos e com tamanhos dentro da grade.
    public static func sanitized(_ widgets: [OverviewWidget]) -> [OverviewWidget] {
        var seen = Set<OverviewWidgetKind>()
        return widgets.compactMap { widget in
            guard seen.insert(widget.kind).inserted else { return nil }
            return OverviewWidget(widget.kind, clamp(widget.span))
        }
    }

    /// Leva o widget para o lugar de `target` (ou para o fim). Recusa se a grade passaria do
    /// limite de linhas e já não passava antes.
    public static func moving(_ kind: OverviewWidgetKind, before target: OverviewWidgetKind?,
                              in widgets: [OverviewWidget], maxRows: Int) -> [OverviewWidget]? {
        guard kind != target, let from = widgets.firstIndex(where: { $0.kind == kind }) else { return nil }
        var result = widgets
        let moved = result.remove(at: from)
        if let target, let index = result.firstIndex(where: { $0.kind == target }) {
            // Indo para trás, entra depois do alvo; para frente, antes: o widget toma o lugar dele.
            let insertion = index >= from ? index + 1 : index
            result.insert(moved, at: min(insertion, result.count))
        } else {
            result.append(moved)
        }
        guard result != widgets, accepts(result, previous: widgets, maxRows: maxRows) else { return nil }
        return result
    }

    /// Novo tamanho, se ainda couber; senão `nil`.
    public static func resizing(_ kind: OverviewWidgetKind, to span: WidgetSpan,
                                in widgets: [OverviewWidget], maxRows: Int) -> [OverviewWidget]? {
        guard let index = widgets.firstIndex(where: { $0.kind == kind }) else { return nil }
        var result = widgets
        result[index].span = clamp(span, maxRows: maxRows)
        guard result != widgets, accepts(result, previous: widgets, maxRows: maxRows) else { return nil }
        return result
    }

    /// Adiciona no fim, no tamanho padrão ou no maior que ainda caiba.
    public static func adding(_ kind: OverviewWidgetKind, to widgets: [OverviewWidget], maxRows: Int) -> [OverviewWidget] {
        guard !widgets.contains(where: { $0.kind == kind }) else { return widgets }
        for span in [kind.defaultSpan, .wide, .small] {
            let result = widgets + [OverviewWidget(kind, span)]
            if pack(result).rows <= maxRows { return result }
        }
        return widgets + [OverviewWidget(kind, .small)]
    }

    public static func removing(_ kind: OverviewWidgetKind, from widgets: [OverviewWidget]) -> [OverviewWidget] {
        widgets.filter { $0.kind != kind }
    }

    /// Uma mudança vale se cabe no limite, ou se pelo menos não piora uma grade que já passava.
    private static func accepts(_ result: [OverviewWidget], previous: [OverviewWidget], maxRows: Int) -> Bool {
        pack(result).rows <= max(maxRows, pack(previous).rows)
    }

    // MARK: Salvar

    private struct Stored: Codable {
        var kind: String
        var columns: Int
        var rows: Int
    }

    public static func encode(_ widgets: [OverviewWidget]) -> Data? {
        try? JSONEncoder().encode(widgets.map { Stored(kind: $0.kind.rawValue, columns: $0.span.columns, rows: $0.span.rows) })
    }

    /// Ignora widgets que não existem mais; `nil` se nada foi salvo ou o dado é ilegível.
    public static func decode(_ data: Data?) -> [OverviewWidget]? {
        guard let data, let stored = try? JSONDecoder().decode([Stored].self, from: data) else { return nil }
        return sanitized(stored.compactMap { item in
            OverviewWidgetKind(rawValue: item.kind).map { OverviewWidget($0, WidgetSpan(columns: item.columns, rows: item.rows)) }
        })
    }
}

/// Faixas de tamanho de um widget: o conteúdo escolhe o que mostrar por elas, para caber sem rolar.
public struct WidgetSizeClass: Equatable, Sendable {
    public enum Width: Int, Comparable, Sendable {
        case narrow, regular, wide
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }
    public enum Height: Int, Comparable, Sendable {
        case short, regular, tall
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public let width: Width
    public let height: Height

    public static let regularWidth: CGFloat = 150
    public static let wideWidth: CGFloat = 300
    public static let regularHeight: CGFloat = 100
    public static let tallHeight: CGFloat = 170

    public init(width: Width, height: Height) {
        self.width = width
        self.height = height
    }

    public init(_ size: CGSize) {
        width = size.width < Self.regularWidth ? .narrow : size.width < Self.wideWidth ? .regular : .wide
        height = size.height < Self.regularHeight ? .short : size.height < Self.tallHeight ? .regular : .tall
    }

    /// Quantas linhas de `rowHeight` (com `spacing` entre elas) cabem em `available`.
    public static func fittingCount(available: CGFloat, rowHeight: CGFloat, spacing: CGFloat = 0) -> Int {
        guard available.isFinite, rowHeight > 0, available >= rowHeight else { return 0 }
        return Int(((available + spacing) / (rowHeight + spacing)).rounded(.down))
    }
}
