import Foundation

/// An interruptible damped spring. Callers carry its velocity into a new target.
public struct NotchSpring: Sendable {
    public let from: Double
    public let to: Double
    public let initialVelocity: Double
    public let damping: Double
    public let frequency: Double

    public init(from: Double, to: Double, initialVelocity: Double = 0,
                damping: Double = 24, frequency: Double = 20) {
        self.from = from
        self.to = to
        self.initialVelocity = initialVelocity
        self.damping = damping
        self.frequency = frequency
    }

    public func value(at elapsed: TimeInterval) -> Double {
        let t = max(0, elapsed)
        let a = from - to
        let b = (initialVelocity + damping * a) / frequency
        return to + exp(-damping * t) * (a * cos(frequency * t) + b * sin(frequency * t))
    }

    public func velocity(at elapsed: TimeInterval) -> Double {
        let t = max(0, elapsed)
        let a = from - to
        let b = (initialVelocity + damping * a) / frequency
        return exp(-damping * t) * (
            (b * frequency - damping * a) * cos(frequency * t)
            - (a * frequency + damping * b) * sin(frequency * t)
        )
    }
}
