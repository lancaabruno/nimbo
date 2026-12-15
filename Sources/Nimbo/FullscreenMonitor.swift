import AppKit
import CoreGraphics
import NimboCore

@MainActor
final class FullscreenMonitor {
    private let screenProvider: () -> NSScreen?
    private let changed: (Bool) -> Void
    private var tokens: [NSObjectProtocol] = []
    private var presentationObservation: NSKeyValueObservation?
    private var timer: Timer?
    private var settleTask: Task<Void, Never>?
    private var systemFullscreen = false
    private var lastValue: Bool?
    private var isActive = true
    /// "É um app normal?" por pid. Perguntar custa uma ida ao servidor de janelas por janela,
    /// e o timer de segurança faz isso a cada 2 s; a resposta só muda quando um app abre,
    /// fecha ou é ativado (as notificações abaixo limpam o cache).
    private var regularApps: [pid_t: Bool] = [:]

    init(screenProvider: @escaping () -> NSScreen?, changed: @escaping (Bool) -> Void) {
        self.screenProvider = screenProvider
        self.changed = changed
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.regularApps.removeAll()
                    self?.refreshAndSettle()
                }
            })
        }
        tokens.append(center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.regularApps.removeAll() }
        })
        presentationObservation = NSApp.observe(\.currentSystemPresentationOptions, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.refreshAndSettle() }
        }
        resume()
    }

    func refreshAndSettle() {
        guard isActive else { return }
        refresh()
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    private func refresh() {
        guard isActive, let screen = screenProvider(),
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        if let active = NSWorkspace.shared.frontmostApplication,
           active.processIdentifier != ownPID, active.activationPolicy == .regular {
            let options = NSApp.currentSystemPresentationOptions
            systemFullscreen = options.contains(.fullScreen) || (options.contains(.hideDock) && options.contains(.hideMenuBar))
        }
        let display = CGDisplayBounds(CGDirectDisplayID(number.uint32Value))
        // Bounds, layer, alpha and owner PID are public window metadata. No window
        // titles, images, screen recording permission or Accessibility access are used.
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let windows: [(pid: pid_t, frame: CGRect)] = info.compactMap { item in
            guard let pid = item[kCGWindowOwnerPID as String] as? Int32, pid != ownPID,
                  let layer = item[kCGWindowLayer as String] as? Int, layer >= 0,
                  (item[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                  let bounds = item[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
                  frame.intersection(display).width > 1, frame.intersection(display).height > 1,
                  isRegularApp(pid) else { return nil }
            return (pid, frame)
        }
        // Evaluate the frontmost app on this display, including its underlying
        // full-screen window if a sheet or dialog is in front of that window.
        let owner = windows.first?.pid
        let fullscreen = windows.contains {
            $0.pid == owner && FullscreenPolicy.coversDisplay(window: $0.frame, display: display,
                                                             safeTop: screen.safeAreaInsets.top,
                                                             systemFullscreen: systemFullscreen)
        }
        if lastValue != fullscreen { lastValue = fullscreen; changed(fullscreen) }
    }

    private func isRegularApp(_ pid: pid_t) -> Bool {
        if let cached = regularApps[pid] { return cached }
        let regular = NSRunningApplication(processIdentifier: pid)?.activationPolicy == .regular
        regularApps[pid] = regular
        return regular
    }

    func resume() {
        isActive = true
        timer?.invalidate()
        // Rede de segurança: as notificações de espaço, app e apresentação já pegam quase tudo.
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refreshAndSettle()
    }

    func suspend() {
        isActive = false
        regularApps.removeAll()
        timer?.invalidate()
        timer = nil
        settleTask?.cancel()
    }

    func stop() {
        suspend()
        for token in tokens { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        tokens.removeAll()
        presentationObservation?.invalidate()
        presentationObservation = nil
    }
}
