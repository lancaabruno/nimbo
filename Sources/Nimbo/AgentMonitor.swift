import AppKit
import Observation
import NimboCore

/// Um pedido de permissão esperando resposta na notch.
struct PendingPermission: Identifiable {
    let id = UUID()
    let agent: AgentKind
    let sessionKey: String
    let project: String
    let summary: PermissionSummary
    let receivedAt: Date
    let connection: HookConnection
}

/// Preferências dos agentes, salvas no UserDefaults.
@MainActor @Observable
final class AgentPreferences {
    var isEnabled: Bool { didSet { save(isEnabled, "agents.enabled") } }
    var permissionCards: Bool { didSet { save(permissionCards, "agents.permissionCards") } }
    var expandOnAttention: Bool { didSet { save(expandOnAttention, "agents.expandOnAttention") } }
    var soundOnDone: Bool { didSet { save(soundOnDone, "agents.soundOnDone") } }
    var soundOnAttention: Bool { didSet { save(soundOnAttention, "agents.soundOnAttention") } }
    var mascotInNotch: Bool { didSet { save(mascotInNotch, "agents.mascotInNotch") } }
    var animateInNotch: Bool { didSet { save(animateInNotch, "agents.animateInNotch") } }
    var eyeTracking: Bool { didSet { save(eyeTracking, "agents.eyeTracking") } }
    var sleepAfter: Double { didSet { UserDefaults.standard.set(sleepAfter, forKey: "agents.sleepAfter") } }
    /// Não perturbe: sem sons, sem abrir a notch e permissões voltam ao terminal.
    var doNotDisturb: Bool { didSet { save(doNotDisturb, "agents.doNotDisturb") } }

    static let sleepChoices: [Double] = [30, 60, 300, 900]

    init() {
        let d = UserDefaults.standard
        func bool(_ key: String, _ fallback: Bool) -> Bool { d.object(forKey: key) as? Bool ?? fallback }
        isEnabled = bool("agents.enabled", true)
        permissionCards = bool("agents.permissionCards", true)
        expandOnAttention = bool("agents.expandOnAttention", true)
        soundOnDone = bool("agents.soundOnDone", true)
        soundOnAttention = bool("agents.soundOnAttention", true)
        mascotInNotch = bool("agents.mascotInNotch", true)
        animateInNotch = bool("agents.animateInNotch", true)
        eyeTracking = bool("agents.eyeTracking", true)
        doNotDisturb = bool("agents.doNotDisturb", false)
        let sleep = d.double(forKey: "agents.sleepAfter")
        sleepAfter = Self.sleepChoices.contains(sleep) ? sleep : 60
    }

    private func save(_ value: Bool, _ key: String) { UserDefaults.standard.set(value, forKey: key) }
}

@MainActor @Observable
final class AgentMonitor {
    let preferences = AgentPreferences()
    private(set) var tracker: AgentTracker
    private(set) var permissions: [PendingPermission] = []
    private(set) var serverState: AgentServer.State = .stopped
    private(set) var hookStatus: [AgentKind: AgentHookConfig.Status] = [:]
    private(set) var setupMessage: String?
    /// Relógio usado pelo humor do mascote (avança nos eventos e nos prazos do rastreador).
    private(set) var now = Date()
    /// Uma reação curta ao clique no mascote.
    private(set) var pokedAt: Date?

    /// Algo pede atenção: o app abre a notch na aba Agentes.
    @ObservationIgnored var onAttention: (() -> Void)?
    @ObservationIgnored private let server = AgentServer()
    @ObservationIgnored private var tickTimer: Timer?
    @ObservationIgnored private var lastSound: [String: Date] = [:]

    init() {
        tracker = AgentTracker(sleepAfter: preferences.sleepAfter)
        server.onStateChange = { [weak self] state in self?.serverState = state }
        server.onRequest = { [weak self] request, connection in self?.handle(request, connection) }
        AgentHookSetup.refreshScriptIfInstalled()
        refreshHookStatus()
        if preferences.isEnabled { server.start() }
    }

    // MARK: Estado para as views

    var sessions: [AgentSession] { tracker.orderedSessions }
    var mood: MascotMood { tracker.mood(at: now) }
    var hasSessions: Bool { !tracker.sessions.isEmpty }
    var isPoked: Bool { pokedAt.map { now.timeIntervalSince($0) < 0.8 } ?? false }

    var statusLine: String {
        if preferences.doNotDisturb { return "Não perturbe ativo" }
        if let activity = tracker.dominantActivity { return activity.label }
        switch mood {
        case .sleeping: return "Cochilando. Nenhum agente ativo."
        default: return "Nenhum agente ativo agora."
        }
    }

    // MARK: Ações

    func setEnabled(_ enabled: Bool) {
        preferences.isEnabled = enabled
        if enabled {
            server.start()
        } else {
            permissions.forEach { $0.connection.respond(body: PermissionSummary.responseBody(allow: nil)) }
            permissions.removeAll()
            server.stop()
            tracker.removeAll()
            touch()
        }
    }

    func setSleepAfter(_ seconds: Double) {
        preferences.sleepAfter = seconds
        tracker.sleepAfter = seconds
        touch()
    }

    func setDoNotDisturb(_ enabled: Bool) {
        preferences.doNotDisturb = enabled
        // Pedidos abertos voltam ao terminal: ninguém vai responder pela notch.
        if enabled { permissions.map(\.id).forEach { decide($0, allow: nil) } }
    }

    /// Responde um pedido: permitir, negar ou `nil` para decidir no terminal.
    func decide(_ id: PendingPermission.ID, allow: Bool?) {
        guard let index = permissions.firstIndex(where: { $0.id == id }) else { return }
        let pending = permissions.remove(at: index)
        pending.connection.respond(body: PermissionSummary.responseBody(allow: allow))
        if !permissions.contains(where: { $0.sessionKey == pending.sessionKey }) {
            tracker.resolvePermission(sessionKey: pending.sessionKey, at: Date())
        }
        touch()
    }

    func focusTerminal(_ session: AgentSession) {
        TerminalFocus.activate(processID: session.processID)
    }

    func focusTerminal(for permission: PendingPermission) {
        TerminalFocus.activate(processID: tracker.sessions[permission.sessionKey]?.processID)
    }

    func poke() {
        pokedAt = Date()
        now = Date()
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(850))
            self?.now = Date()
        }
    }

    func refreshHookStatus() {
        for agent in AgentKind.allCases { hookStatus[agent] = AgentHookSetup.status(agent) }
    }

    func connect(_ agent: AgentKind) {
        do {
            try AgentHookSetup.install(agent)
            setupMessage = agent == .codex && !AgentHookSetup.codexHooksEnabled
                ? "Hooks do Codex instalados. Ative-os com [features] hooks = true em ~/.codex/config.toml."
                : "\(agent.displayName) conectado. Sessões novas já aparecem no Nimbo."
        } catch {
            setupMessage = error.localizedDescription
        }
        refreshHookStatus()
    }

    func disconnect(_ agent: AgentKind) {
        do {
            try AgentHookSetup.uninstall(agent)
            setupMessage = "\(agent.displayName) desconectado do Nimbo."
        } catch {
            setupMessage = error.localizedDescription
        }
        refreshHookStatus()
    }

    func stop() {
        tickTimer?.invalidate()
        permissions.forEach { $0.connection.respond(body: PermissionSummary.responseBody(allow: nil)) }
        permissions.removeAll()
        server.stop()
    }

    // MARK: Eventos

    private func handle(_ request: HTTPRequest, _ connection: HookConnection) {
        guard request.method == "POST", request.path == "/hook",
              let agent = request.query["agent"].flatMap(AgentKind.init(rawValue:)) else {
            connection.respond(status: 404)
            return
        }
        let pid = request.headers["x-nimbo-ppid"].flatMap { Int32($0) }
        guard let event = AgentEvent.parse(body: request.body, agent: agent, event: request.query["event"], processID: pid) else {
            connection.respond(status: 400)
            return
        }
        let isPermission = event.name == "PermissionRequest"
        if !isPermission { connection.respond() }

        let transition = tracker.apply(event, at: Date())
        touch()

        if isPermission {
            receivePermission(event, body: request.body, connection: connection)
        } else {
            react(to: transition)
        }
    }

    private func receivePermission(_ event: AgentEvent, body: Data, connection: HookConnection) {
        let key = "\(event.agent.rawValue):\(event.sessionID)"
        guard preferences.permissionCards, !preferences.doNotDisturb else {
            // Sem cards: o agente pergunta no próprio terminal, como sempre.
            connection.respond(body: PermissionSummary.responseBody(allow: nil))
            react(to: .needsAttention)
            return
        }
        let pending = PendingPermission(agent: event.agent, sessionKey: key,
                                        project: tracker.sessions[key]?.displayName ?? event.agent.displayName,
                                        summary: PermissionSummary.make(from: body), receivedAt: Date(),
                                        connection: connection)
        connection.onClosed = { [weak self] in
            // Respondido no terminal (ou o agente encerrou): o card some sozinho.
            guard let self, let index = self.permissions.firstIndex(where: { $0.id == pending.id }) else { return }
            self.permissions.remove(at: index)
            if !self.permissions.contains(where: { $0.sessionKey == key }) {
                self.tracker.resolvePermission(sessionKey: key, at: Date())
            }
            self.touch()
        }
        permissions.append(pending)
        // Antes do tempo limite do hook, devolve ao terminal para o agente não ficar preso.
        let id = pending.id
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Double(AgentHookConfig.permissionTimeout - 15)))
            self?.decide(id, allow: nil)
        }
        react(to: .needsAttention)
    }

    private func react(to transition: AgentTransition) {
        guard !preferences.doNotDisturb else { return }
        switch transition {
        case .needsAttention:
            if preferences.soundOnAttention { play("Ping", key: "attention") }
            if preferences.expandOnAttention { onAttention?() }
        case .finished:
            if preferences.soundOnDone { play("Glass", key: "done") }
        case .failed:
            if preferences.soundOnDone { play("Basso", key: "error") }
        case .none:
            break
        }
    }

    /// Sons curtos do sistema, no máximo um do mesmo tipo a cada 10 s.
    private func play(_ name: String, key: String) {
        let date = Date()
        if let last = lastSound[key], date.timeIntervalSince(last) < 10 { return }
        lastSound[key] = date
        NSSound(named: NSSound.Name(name))?.play()
    }

    /// Atualiza o relógio e agenda um único timer para o próximo prazo do rastreador.
    private func touch() {
        now = Date()
        tickTimer?.invalidate()
        tickTimer = nil
        guard let deadline = tracker.nextDeadline(after: now) else { return }
        let timer = Timer(fire: deadline.addingTimeInterval(0.05), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.tracker.tick(at: Date())
                self.touch()
            }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }
}
