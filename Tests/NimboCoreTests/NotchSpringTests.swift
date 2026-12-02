import Foundation
import Testing
@testable import NimboCore

struct NotchSpringTests {
    @Test func expandsContinuouslyWithSmallOvershoot() {
        let spring = NotchSpring(from: 0, to: 1)
        let samples = (0...90).map { spring.value(at: Double($0) / 100) }
        #expect(abs(samples[0]) < 0.000001)
        #expect(samples[1] > 0 && samples[1] < 0.1)
        #expect((samples.max() ?? 0) > 1.01)
        #expect((samples.max() ?? 2) < 1.04)
        #expect(abs((samples.last ?? 0) - 1) < 0.001)
        #expect(spring.value(at: 0.1) < 0.65)
    }

    @Test func reversingPreservesPositionAndVelocity() {
        let opening = NotchSpring(from: 230, to: 560)
        let position = opening.value(at: 0.08)
        let velocity = opening.velocity(at: 0.08)
        let closing = NotchSpring(from: position, to: 230, initialVelocity: velocity)
        #expect(abs(closing.value(at: 0) - position) < 0.000001)
        #expect(abs(closing.velocity(at: 0) - velocity) < 0.000001)
        #expect(abs(closing.value(at: NotchSpring.expansionDuration) - 230) < 0.1)
    }
}
