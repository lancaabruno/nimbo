import Foundation
import Testing
@testable import NimboCore

@Suite("Notch recolhida")
struct CollapsedDisplayTests {
    @Test("Guarda e lê a escolha; valor desconhecido volta para a bateria")
    func storage() {
        for display in [CollapsedDisplay.nothing, .cycle] + CollapsedItem.allCases.map(CollapsedDisplay.item) {
            #expect(CollapsedDisplay(storage: display.storage) == display)
        }
        #expect(CollapsedDisplay(storage: nil) == .item(.battery))
        #expect(CollapsedDisplay(storage: "???") == .item(.battery))
    }

    @Test("Revezar segue a ordem fixa e pula o que está sem dado")
    func rotation() {
        let all = Set(CollapsedItem.allCases)
        #expect(CollapsedDisplay.cycle.rotation(cycleItems: [.clock, .battery, .weather], available: all)
                == [.battery, .weather, .clock])
        #expect(CollapsedDisplay.cycle.rotation(cycleItems: [.clock, .weather], available: [.clock]) == [.clock])
        #expect(CollapsedDisplay.item(.focusMode).rotation(cycleItems: [], available: [.battery]).isEmpty)
        #expect(CollapsedDisplay.nothing.rotation(cycleItems: Set(CollapsedItem.allCases), available: all).isEmpty)
    }

    @Test("Troca de item a cada intervalo e volta ao começo")
    func current() {
        let rotation: [CollapsedItem] = [.battery, .clock, .date]
        let start = Date(timeIntervalSinceReferenceDate: 300) // múltiplo de 5
        #expect(CollapsedDisplay.current(of: rotation, at: start, interval: 5) == .battery)
        #expect(CollapsedDisplay.current(of: rotation, at: start.addingTimeInterval(4.9), interval: 5) == .battery)
        #expect(CollapsedDisplay.current(of: rotation, at: start.addingTimeInterval(5), interval: 5) == .clock)
        #expect(CollapsedDisplay.current(of: rotation, at: start.addingTimeInterval(15), interval: 5) == .battery)
        #expect(CollapsedDisplay.current(of: [.clock], at: start, interval: 5) == .clock)
        #expect(CollapsedDisplay.current(of: [], at: start, interval: 5) == nil)
    }

    @Test("A largura segue o item mais largo da vez; bateria e nada não crescem a notch")
    func width() {
        #expect(CollapsedDisplay.extraWidth(for: [.battery]) == 0)
        #expect(CollapsedDisplay.extraWidth(for: []) == 0)
        #expect(CollapsedDisplay.extraWidth(for: [.clock]) == (CollapsedItem.clock.contentWidth - 22) * 2)
        #expect(CollapsedDisplay.extraWidth(for: [.clock, .focusMode, .battery])
                == CollapsedDisplay.extraWidth(for: [.focusMode]))
    }
}
