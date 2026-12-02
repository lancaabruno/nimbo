import Foundation

/// Uses a deadline rather than counting ticks, so sleep and delayed callbacks don't drift.
public struct FocusSession: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Sendable { case ready, running, paused, completed }
    public private(set) var status: Status = .ready
    public private(set) var duration: TimeInterval
    public private(set) var deadline: Date?
    private var pausedRemaining: TimeInterval

    public init(minutes: Int = 25) {
        duration = TimeInterval(min(180, max(1, minutes)) * 60)
        pausedRemaining = duration
    }

    public func remaining(at date: Date) -> TimeInterval {
        if status == .completed { return 0 }
        if let deadline { return max(0, deadline.timeIntervalSince(date)) }
        return pausedRemaining
    }

    public func progress(at date: Date) -> Double {
        min(1, max(0, 1 - remaining(at: date) / duration))
    }

    public mutating func start(at date: Date) {
        guard status != .running else { return }
        if status == .completed { pausedRemaining = duration }
        deadline = date.addingTimeInterval(pausedRemaining)
        status = .running
    }

    public mutating func pause(at date: Date) {
        guard status == .running else { return }
        if finishIfNeeded(at: date) { return }
        pausedRemaining = remaining(at: date)
        deadline = nil
        status = .paused
    }

    /// Returns true only on the transition to completed.
    @discardableResult
    public mutating func finishIfNeeded(at date: Date) -> Bool {
        guard status == .running, let deadline, deadline <= date else { return false }
        status = .completed
        self.deadline = nil
        pausedRemaining = 0
        return true
    }

    public mutating func reset(minutes: Int? = nil) {
        self = FocusSession(minutes: minutes ?? Int(duration / 60))
    }

    public func formattedRemaining(at date: Date) -> String {
        let seconds = Int(ceil(remaining(at: date)))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}
