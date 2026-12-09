import AppKit
import ApplicationServices
import NimboCore
import Observation

/// Um pedido de AirDrop esperando resposta. Aceitar e recusar apertam os botões do próprio
/// aviso do macOS: o Nimbo não recebe o arquivo, só responde por você.
struct AirDropRequest: Identifiable, Equatable {
    /// Um elemento do aviso e a ação que o aperta.
    struct Target {
        let element: AXUIElement
        let action: String
        func perform() { AXUIElementPerformAction(element, action as CFString) }
    }

    let id = UUID()
    let message: String
    /// O aviso inteiro, para saber se ainda está na tela.
    fileprivate let anchor: AXUIElement
    fileprivate let accept: Target
    fileprivate let decline: Target?
    var canDecline: Bool { decline != nil }

    static func == (lhs: AirDropRequest, rhs: AirDropRequest) -> Bool { lhs.id == rhs.id }
}

/// Acompanha os avisos da Central de Notificações pela Acessibilidade e reconhece os de AirDrop.
/// Não há API pública para isso; se o macOS mudar o aviso, o pedido continua no sistema.
@MainActor @Observable
final class AirDropMonitor {
    private(set) var request: AirDropRequest?
    @ObservationIgnored var onRequest: (() -> Void)?
    @ObservationIgnored var onCleared: (() -> Void)?

    @ObservationIgnored private var observer: AXObserver?
    @ObservationIgnored private var observedPID: pid_t = 0
    @ObservationIgnored private var watchTimer: Timer?
    @ObservationIgnored private var launchToken: NSObjectProtocol?
    @ObservationIgnored private var isRunning = false

    nonisolated private static let bundleID = "com.apple.notificationcenterui"

    func start() {
        guard !isRunning else { return }
        isRunning = true
        attach()
        // A Central de Notificações pode reiniciar (ex.: ao esconder itens da barra de menus).
        launchToken = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard app?.bundleIdentifier == Self.bundleID else { return }
            MainActor.assumeIsolated { self?.detach(); self?.attach() }
        }
    }

    func stop() {
        isRunning = false
        detach()
        if let launchToken { NSWorkspace.shared.notificationCenter.removeObserver(launchToken) }
        launchToken = nil
        clear()
    }

    /// Chamado quando a permissão de Acessibilidade pode ter mudado.
    func retry() { if isRunning && observer == nil { attach() } }

    func accept() { respond(with: request?.accept) }
    func decline() { respond(with: request?.decline) }

    /// Deixa o pedido só no aviso do sistema.
    func dismiss() { clear() }

    private func respond(with target: AirDropRequest.Target?) {
        guard let target else { return }
        target.perform()
        clear()
    }

    private func clear() {
        guard request != nil else { return }
        request = nil
        watchTimer?.invalidate()
        watchTimer = nil
        onCleared?()
    }

    // MARK: Observação

    private func attach() {
        guard AXIsProcessTrusted(), observer == nil,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).first else { return }
        let pid = app.processIdentifier
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            let monitor = Unmanaged<AirDropMonitor>.fromOpaque(refcon).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.scanSoon() }
        }
        guard AXObserverCreate(pid, callback, &created) == .success, let created else { return }
        let appElement = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXWindowCreatedNotification, kAXCreatedNotification, kAXLayoutChangedNotification] {
            AXObserverAddNotification(created, appElement, name as CFString, refcon)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .defaultMode)
        observer = created
        observedPID = pid
        scan()
    }

    private func detach() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        observer = nil
        observedPID = 0
    }

    /// O aviso entra animado; lê de novo logo depois para pegar os textos já preenchidos.
    private func scanSoon() {
        scan()
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            self?.scan()
        }
    }

    private func scan() {
        guard observedPID != 0, request == nil else { return }
        let app = AXUIElementCreateApplication(observedPID)
        guard let found = findAirDrop(in: app, depth: 0) else { return }
        request = found
        // Enquanto o pedido está na notch, confere se ainda existe no sistema (respondido lá ou sumiu).
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkStillPresent() }
        }
        RunLoop.main.add(timer, forMode: .common)
        watchTimer = timer
        onRequest?()
    }

    private func checkStillPresent() {
        guard let request else { return }
        var role: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(request.anchor, kAXRoleAttribute as CFString, &role)
        if result != .success { clear() }
    }

    /// Procura um elemento com ação de aceitar cujos textos mencionam AirDrop.
    private func findAirDrop(in element: AXUIElement, depth: Int) -> AirDropRequest? {
        guard depth < 14 else { return nil }
        let actions = Self.actions(of: element)
        if actions.contains(where: { AirDropPrompt.matches($0, AirDropPrompt.acceptWords) }) {
            let texts = Self.texts(in: element, depth: 0)
            if AirDropPrompt.isAirDrop(texts: texts, actions: actions),
               let accept = actions.first(where: { AirDropPrompt.matches($0, AirDropPrompt.acceptWords) }) {
                let decline = actions.first { AirDropPrompt.matches($0, AirDropPrompt.declineWords) }
                return AirDropRequest(message: AirDropPrompt.message(from: texts), anchor: element,
                                      accept: .init(element: element, action: accept),
                                      decline: decline.map { .init(element: element, action: $0) })
            }
        }
        // Botões de aceitar/recusar como filhos: a ação fica no botão, os textos no pai.
        let children = Self.children(of: element)
        let buttons = children.filter { Self.string(of: $0, kAXRoleAttribute) == kAXButtonRole }
        if let accept = buttons.first(where: { AirDropPrompt.matches(Self.title(of: $0), AirDropPrompt.acceptWords) }) {
            let texts = Self.texts(in: element, depth: 0)
            if texts.contains(where: { $0.localizedCaseInsensitiveContains("AirDrop") }) {
                let decline = buttons.first { AirDropPrompt.matches(Self.title(of: $0), AirDropPrompt.declineWords) }
                return AirDropRequest(message: AirDropPrompt.message(from: texts), anchor: element,
                                      accept: .init(element: accept, action: kAXPressAction),
                                      decline: decline.map { .init(element: $0, action: kAXPressAction) })
            }
        }
        for child in children {
            if let found = findAirDrop(in: child, depth: depth + 1) { return found }
        }
        return nil
    }

    // MARK: AX

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private static func actions(of element: AXUIElement) -> [String] {
        var names: CFArray?
        guard AXUIElementCopyActionNames(element, &names) == .success else { return [] }
        return names as? [String] ?? []
    }

    fileprivate static func string(of element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func title(of element: AXUIElement) -> String {
        string(of: element, kAXTitleAttribute) ?? string(of: element, kAXDescriptionAttribute) ?? ""
    }

    private static func texts(in element: AXUIElement, depth: Int) -> [String] {
        guard depth < 8 else { return [] }
        var result: [String] = []
        for attribute in [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute] {
            if let text = string(of: element, attribute), !text.isEmpty { result.append(text) }
        }
        for child in children(of: element) { result += texts(in: child, depth: depth + 1) }
        return result
    }
}
