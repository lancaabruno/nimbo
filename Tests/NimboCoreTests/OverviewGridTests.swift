import CoreGraphics
import Foundation
import Testing
@testable import NimboCore

@Suite("Grade do Resumo")
struct OverviewGridTests {
    private func positions(_ widgets: [OverviewWidget]) -> [OverviewWidgetKind: [Int]] {
        Dictionary(uniqueKeysWithValues: OverviewGrid.pack(widgets).placements.map { ($0.kind, [$0.column, $0.row]) })
    }

    @Test("O padrão ocupa duas linhas cheias, sem buracos")
    func defaultLayout() {
        let layout = OverviewGrid.pack(OverviewGrid.defaultWidgets)
        #expect(layout.rows == 2)
        #expect(layout.emptyCells.isEmpty)
        #expect(positions(OverviewGrid.defaultWidgets) == [
            .calendar: [0, 0], .weather: [2, 0], .agents: [3, 0], .music: [0, 1], .notes: [2, 1],
        ])
    }

    @Test("Encaixe denso: um widget pequeno preenche o buraco deixado antes")
    func densePacking() {
        let widgets = [OverviewWidget(.calendar, .large), OverviewWidget(.music, .extraWide), OverviewWidget(.weather, .small)]
        // Calendário 2×2 à esquerda; a música (4 colunas) não cabe ao lado e desce; o clima volta para o alto.
        #expect(positions(widgets) == [.calendar: [0, 0], .music: [0, 2], .weather: [2, 0]])
        #expect(OverviewGrid.pack(widgets).rows == 3)
    }

    @Test("As linhas dividem a altura disponível: a grade sempre cabe")
    func framesFillTheArea() {
        let layout = OverviewGrid.pack(OverviewGrid.defaultWidgets)
        let frames = layout.frames(in: CGSize(width: 430, height: 190), spacing: 10)
        #expect(frames[.calendar] == CGRect(x: 0, y: 0, width: 210, height: 90))
        #expect(frames[.agents] == CGRect(x: 330, y: 0, width: 100, height: 90))
        #expect(frames[.notes] == CGRect(x: 220, y: 100, width: 210, height: 90))
        let union = frames.values.reduce(CGRect.null) { $0.union($1) }
        #expect(union == CGRect(x: 0, y: 0, width: 430, height: 190))
    }

    @Test("Limite de linhas pela altura, entre 2 e 4")
    func maxRows() {
        #expect(OverviewGrid.maxRows(forHeight: 140, spacing: 10) == 2)
        #expect(OverviewGrid.maxRows(forHeight: 200, spacing: 10) == 3)
        #expect(OverviewGrid.maxRows(forHeight: 400, spacing: 10) == 4)
        #expect(OverviewGrid.maxRows(forHeight: .nan, spacing: 10) == 2)
    }

    @Test("Mover toma o lugar do alvo, para frente e para trás")
    func move() {
        let widgets = OverviewGrid.defaultWidgets
        let forward = OverviewGrid.moving(.calendar, before: .agents, in: widgets, maxRows: 2)
        #expect(forward?.map(\.kind) == [.weather, .agents, .calendar, .music, .notes])
        let backward = OverviewGrid.moving(.notes, before: .weather, in: widgets, maxRows: 4)
        #expect(backward?.map(\.kind) == [.calendar, .notes, .weather, .agents, .music])
        let end = OverviewGrid.moving(.calendar, before: nil, in: widgets, maxRows: 4)
        #expect(end?.last?.kind == .calendar)
        #expect(OverviewGrid.moving(.calendar, before: .calendar, in: widgets, maxRows: 4) == nil)
    }

    @Test("Redimensionar recusa o que passaria do limite de linhas")
    func resize() {
        let widgets = OverviewGrid.defaultWidgets
        // Calendário 2×2 empurra a música e as notas para uma terceira linha.
        #expect(OverviewGrid.resizing(.calendar, to: .large, in: widgets, maxRows: 2) == nil)
        let taller = OverviewGrid.resizing(.calendar, to: .large, in: widgets, maxRows: 3)
        #expect(taller?.first?.span == .large)
        // Tamanhos fora da grade são presos a ela.
        let clamped = OverviewGrid.resizing(.weather, to: WidgetSpan(columns: 9, rows: 0), in: widgets, maxRows: 4)
        #expect(clamped?.first { $0.kind == .weather }?.span == WidgetSpan(columns: 4, rows: 1))
        // Uma grade que já passava do limite (o painel diminuiu) ainda aceita mudanças que não pioram.
        let crowded = [OverviewWidget(.calendar, .extraLarge), OverviewWidget(.music, .extraWide)]
        #expect(OverviewGrid.resizing(.music, to: .wide, in: crowded, maxRows: 2) != nil)
    }

    @Test("Adicionar entra no maior tamanho que cabe; remover tira")
    func addAndRemove() {
        let without = OverviewGrid.removing(.notes, from: OverviewGrid.defaultWidgets)
        #expect(!without.contains { $0.kind == .notes })
        let added = OverviewGrid.adding(.focus, to: without, maxRows: 2)
        #expect(added.last == OverviewWidget(.focus, .small))
        #expect(OverviewGrid.pack(added).rows == 2)
        #expect(OverviewGrid.adding(.focus, to: added, maxRows: 2) == added)
    }

    @Test("Salvar e ler, ignorando widgets que não existem mais")
    func storage() throws {
        let data = try #require(OverviewGrid.encode(OverviewGrid.defaultWidgets))
        #expect(OverviewGrid.decode(data) == OverviewGrid.defaultWidgets)
        let legacy = Data(#"[{"kind":"radio","columns":1,"rows":1},{"kind":"music","columns":7,"rows":1},{"kind":"music","columns":1,"rows":1}]"#.utf8)
        #expect(OverviewGrid.decode(legacy) == [OverviewWidget(.music, WidgetSpan(columns: 4, rows: 1))])
        #expect(OverviewGrid.decode(nil) == nil)
        #expect(OverviewGrid.decode(Data("oops".utf8)) == nil)
        #expect(OverviewGrid.decode(Data("[]".utf8)) == [])
    }
}

@Suite("Tamanho dos widgets")
struct WidgetSizeClassTests {
    @Test("Faixas por largura e altura")
    func classes() {
        #expect(WidgetSizeClass(CGSize(width: 100, height: 88)) == WidgetSizeClass(width: .narrow, height: .short))
        #expect(WidgetSizeClass(CGSize(width: 210, height: 120)) == WidgetSizeClass(width: .regular, height: .regular))
        #expect(WidgetSizeClass(CGSize(width: 430, height: 190)) == WidgetSizeClass(width: .wide, height: .tall))
    }

    @Test("Quantas linhas cabem")
    func fitting() {
        #expect(WidgetSizeClass.fittingCount(available: 100, rowHeight: 30, spacing: 5) == 3)
        #expect(WidgetSizeClass.fittingCount(available: 29, rowHeight: 30) == 0)
        #expect(WidgetSizeClass.fittingCount(available: .infinity, rowHeight: 30) == 0)
    }
}
