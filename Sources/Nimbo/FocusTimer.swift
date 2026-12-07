import AppKit
import NimboCore
import Observation

@MainActor @Observable
final class FocusTimer {
    private(set) var session: FocusSession
    private(set) var now = Date()
    private(set) var completedToday: Int
    private var completionDay: Date
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        session = defaults.data(forKey: "focus.session")
            .flatMap { try? JSONDecoder().decode(FocusSession.self, from: $0) } ?? FocusSession()
        completionDay = defaults.object(forKey: "focus.day") as? Date ?? Date()
        completedToday = defaults.integer(forKey: "focus.completed")
        refresh(playSound: false)
        if session.status == .running { startTicking() }
    }

    var display: String { session.formattedRemaining(at: now) }
    var progress: Double { session.progress(at: now) }
    var isRunning: Bool { session.status == .running }
    var statusText: String {
        switch session.status {
        case .ready: L10n.t("Seu próximo momento de foco.", "Your next moment of focus.")
        case .running: L10n.t("Uma coisa de cada vez.", "One thing at a time.")
        case .paused: L10n.t("Respire. Continue quando quiser.", "Breathe. Continue when you're ready.")
        case .completed: L10n.t("Bom trabalho. Hora de uma pausa.", "Nice work. Time for a break.")
        }
    }

    func toggle() {
        refresh()
        if isRunning {
            session.pause(at: now)
            stopTicking()
        } else {
            session.start(at: now)
            startTicking()
        }
        save()
    }

    func reset(minutes: Int? = nil) {
        stopTicking()
        session.reset(minutes: minutes)
        now = Date()
        save()
    }

    func refresh(playSound: Bool = true) {
        now = Date()
        if !Calendar.current.isDate(completionDay, inSameDayAs: now) {
            completedToday = 0
            completionDay = now
            save()
        }
        if session.finishIfNeeded(at: now) {
            completedToday += 1
            stopTicking()
            save()
            if playSound, UserDefaults.standard.object(forKey: "focus.sound") as? Bool ?? true {
                if NSSound(named: NSSound.Name("Glass"))?.play() != true { NSSound.beep() }
            }
        }
    }

    private func startTicking() {
        stopTicking()
        let source = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        source.tolerance = 0.15
        RunLoop.main.add(source, forMode: .common)
        timer = source
    }

    func stopTicking() { timer?.invalidate(); timer = nil }

    private func save() {
        if let data = try? JSONEncoder().encode(session) { defaults.set(data, forKey: "focus.session") }
        defaults.set(completedToday, forKey: "focus.completed")
        defaults.set(completionDay, forKey: "focus.day")
    }
}
