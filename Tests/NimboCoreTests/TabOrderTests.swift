import Testing
@testable import NimboCore

@Suite("Ordem das abas")
struct TabOrderTests {
    let all = ["a", "b", "c", "d"]

    @Test("Sem ordem salva, fica a padrão")
    func defaultOrder() {
        #expect(TabOrder.resolve(saved: [], all: all) == all)
    }

    @Test("Respeita a ordem salva e descarta nomes antigos e repetidos")
    func savedOrder() {
        #expect(TabOrder.resolve(saved: ["d", "x", "a", "d", "c", "b"], all: all) == ["d", "a", "c", "b"])
    }

    @Test("Aba nova entra depois da vizinha padrão")
    func newTab() {
        #expect(TabOrder.resolve(saved: ["d", "a", "b"], all: all) == ["d", "a", "b", "c"])
        #expect(TabOrder.resolve(saved: ["c", "b"], all: ["a", "b", "c"]) == ["a", "c", "b"])
    }

    @Test("Move uma posição e para nas pontas")
    func move() {
        #expect(TabOrder.move("b", by: -1, in: all) == ["b", "a", "c", "d"])
        #expect(TabOrder.move("d", by: 1, in: all) == all)
        #expect(TabOrder.move("a", by: -1, in: all) == all)
    }
}
