import Foundation

/// Humor do mascote, derivado das sessões.
public enum MascotMood: Hashable, Sendable {
    case idle, thinking, typing, juggling(Int), compacting, attention, error, happy, sleeping

    /// Estados que animam continuamente; os demais desenham um quadro parado na notch retraída.
    public var isLively: Bool {
        switch self {
        case .idle, .sleeping: false
        default: true
        }
    }
}

/// Máquina de estados das sessões de agentes. Pura: o tempo entra como parâmetro.
public struct AgentTracker: Equatable, Sendable {
    /// Tempo mostrando "Concluído" antes de voltar a aguardar.
    public static let doneDuration: TimeInterval = 6
    /// Tempo mostrando um erro antes de voltar a aguardar.
    public static let errorDuration: TimeInterval = 10
    /// Sessão ocupada sem nenhum evento por este tempo é considerada parada (agente fechado à força).
    public static let busyTimeout: TimeInterval = 10 * 60
    /// Sessão sem eventos por este tempo sai da lista.
    public static let staleTimeout: TimeInterval = 45 * 60

    public private(set) var sessions: [String: AgentSession] = [:]
    /// Último evento de qualquer sessão; base para o mascote adormecer.
    public private(set) var lastActivity: Date?
    public var sleepAfter: TimeInterval

    public init(sleepAfter: TimeInterval = 60) { self.sleepAfter = sleepAfter }

    /// Sessões em ordem: quem pede atenção primeiro, depois as mais recentes.
    public var orderedSessions: [AgentSession] {
        sessions.values.sorted {
            if $0.activity.priority != $1.activity.priority { return $0.activity.priority > $1.activity.priority }
            return $0.lastEvent > $1.lastEvent
        }
    }

    /// Atividade de maior prioridade entre todas as sessões.
    public var dominantActivity: AgentActivity? { orderedSessions.first?.activity }

    public func mood(at now: Date) -> MascotMood {
        guard let session = orderedSessions.first else {
            return isAsleep(at: now) ? .sleeping : .idle
        }
        switch session.activity {
        case .waiting: return .attention
        case .error: return .error
        case .subagents(let count): return .juggling(count)
        case .working: return .typing
        case .thinking: return .thinking
        case .compacting: return .compacting
        case .done: return .happy
        case .idle: return isAsleep(at: now) ? .sleeping : .idle
        }
    }

    private func isAsleep(at now: Date) -> Bool {
        guard let lastActivity else { return true }
        return now.timeIntervalSince(lastActivity) >= sleepAfter
    }

    /// Aplica um evento de hook. Retorna o que mudou para o app reagir (som, abrir a notch).
    @discardableResult
    public mutating func apply(_ event: AgentEvent, at now: Date) -> AgentTransition {
        // Forks internos do Claude (sugestão do próximo prompt) não são trabalho de verdade.
        if event.isPhantomFork { return .none }
        let key = "\(event.agent.rawValue):\(event.sessionID)"
        if event.name == "SessionEnd" {
            sessions[key] = nil
            lastActivity = now
            return .none
        }
        var session = sessions[key] ?? AgentSession(agent: event.agent, sessionID: event.sessionID, at: now)
        if let cwd = event.cwd { session.cwd = cwd }
        if let title = event.title { session.title = title }
        if let pid = event.processID, pid > 1 { session.processID = pid }
        session.lastEvent = now
        lastActivity = now

        let previous = session.activity
        var next = previous
        var transition = AgentTransition.none
        // Os hooks do Claude rodam em paralelo e podem chegar fora de ordem. Eventos que só
        // continuam um trabalho (fim de ferramenta, de subagente, de compactação) não podem
        // reacender uma sessão que já terminou o turno.
        let isTurnActive = previous.isBusy || { if case .waiting = previous { return true }; return false }()

        switch event.name {
        case "SessionStart":
            if sessions[key] == nil { next = .idle }
        case "UserPromptSubmit":
            session.subagents = 0
            next = .thinking
        case "PreToolUse":
            let tool = event.toolName == AgentPromptInfo.wrapUpTool ? "" : event.toolName ?? ""
            next = session.subagents > 0 ? .subagents(count: session.subagents) : .working(tool: tool)
        case "PostToolUse", "PostToolUseFailure":
            if event.isInterrupt { next = .idle; session.subagents = 0 }
            else if !isTurnActive { break }
            else { next = session.subagents > 0 ? .subagents(count: session.subagents) : .thinking }
        case "SubagentStart":
            session.subagents += 1
            next = .subagents(count: session.subagents)
        case "SubagentStop":
            session.subagents = max(0, session.subagents - 1)
            guard isTurnActive else { break }
            next = session.subagents > 0 ? .subagents(count: session.subagents) : .thinking
        case "PreCompact":
            next = .compacting
        case "PostCompact":
            if isTurnActive { next = .thinking }
        case "PermissionRequest":
            next = .waiting(reason: L10n.t("Pede permissão: \(event.toolName ?? "ferramenta")", "Asking permission: \(event.toolName ?? "tool")"))
            transition = .needsAttention
        case "Elicitation":
            next = .waiting(reason: L10n.t("Precisa da sua resposta", "Needs your answer"))
            transition = .needsAttention
        case "Notification":
            switch event.notificationType {
            case "permission_prompt":
                next = .waiting(reason: L10n.t("Pede permissão no terminal", "Asking permission in the terminal"))
                transition = .needsAttention
            case "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input":
                next = .waiting(reason: L10n.t("Precisa da sua resposta", "Needs your answer"))
                transition = .needsAttention
            case "idle_prompt":
                // O agente está parado esperando um prompt novo: nada está rodando
                // (cobre interrupções, que não disparam Stop).
                session.subagents = 0
                if session.prompt == nil { next = .idle }
            default:
                break
            }
        case "Stop":
            session.subagents = 0
            // Se o turno deixou uma pergunta, o aviso abaixo mantém a sessão esperando você.
            next = .done
            transition = .finished
        case "StopFailure":
            session.subagents = 0
            next = .error(message: Self.failureMessage(event.notificationType ?? event.message))
            transition = .failed
        case "Interrupt":
            session.subagents = 0
            next = .idle
        default:
            break
        }

        switch event.prompt {
        case .show(let info):
            let isNew = session.prompt != info
            session.prompt = info
            next = .waiting(reason: info.kind == .nextStep ? L10n.t("Espera sua decisão", "Waiting for your decision") : L10n.t("Precisa da sua resposta", "Needs your answer"))
            var wasWaiting = false
            if case .waiting = previous { wasWaiting = true }
            if isNew || !wasWaiting { transition = .needsAttention }
        case .clear:
            session.prompt = nil
        case .keep:
            // Uma pergunta sua continua aberta: nenhum evento atrasado tira o aviso.
            if let prompt = session.prompt {
                next = .waiting(reason: prompt.kind == .nextStep ? L10n.t("Espera sua decisão", "Waiting for your decision") : L10n.t("Precisa da sua resposta", "Needs your answer"))
            }
        }

        if next != previous { session.activitySince = now }
        session.activity = next
        sessions[key] = session
        return transition
    }

    /// Você viu o aviso e o dispensou na notch (a resposta continua no app do agente).
    public mutating func dismissPrompt(sessionKey: String, at now: Date) {
        guard var session = sessions[sessionKey], session.prompt != nil else { return }
        session.prompt = nil
        if case .waiting = session.activity {
            session.activity = .idle
            session.activitySince = now
        }
        sessions[sessionKey] = session
    }

    /// Sessões que esperam uma resposta sua no app do agente, mais recentes primeiro.
    public var pendingPrompts: [AgentSession] {
        sessions.values.filter { $0.prompt != nil }.sorted { $0.lastEvent > $1.lastEvent }
    }

    /// O pedido de permissão foi respondido (no Nimbo ou no terminal).
    public mutating func resolvePermission(sessionKey: String, at now: Date) {
        guard var session = sessions[sessionKey], case .waiting = session.activity else { return }
        session.activity = session.subagents > 0 ? .subagents(count: session.subagents) : .thinking
        session.activitySince = now
        sessions[sessionKey] = session
    }

    /// Avança estados que dependem do tempo. Retorna true se algo mudou.
    @discardableResult
    public mutating func tick(at now: Date) -> Bool {
        var changed = false
        for (key, var session) in sessions {
            let quiet = now.timeIntervalSince(session.lastEvent)
            if quiet >= Self.staleTimeout {
                sessions[key] = nil
                changed = true
                continue
            }
            let inState = now.timeIntervalSince(session.activitySince)
            var next = session.activity
            switch session.activity {
            case .done where inState >= Self.doneDuration: next = .idle
            case .error where inState >= Self.errorDuration: next = .idle
            case .thinking, .working, .subagents, .compacting:
                if quiet >= Self.busyTimeout { next = .idle; session.subagents = 0 }
            default: break
            }
            if next != session.activity {
                session.activity = next
                session.activitySince = now
                sessions[key] = session
                changed = true
            }
        }
        return changed
    }

    /// Próximo instante em que `tick` pode mudar algo (para agendar um único timer).
    public func nextDeadline(after now: Date) -> Date? {
        var dates: [Date] = []
        for session in sessions.values {
            dates.append(session.lastEvent.addingTimeInterval(Self.staleTimeout))
            switch session.activity {
            case .done: dates.append(session.activitySince.addingTimeInterval(Self.doneDuration))
            case .error: dates.append(session.activitySince.addingTimeInterval(Self.errorDuration))
            case .thinking, .working, .subagents, .compacting:
                dates.append(session.lastEvent.addingTimeInterval(Self.busyTimeout))
            default: break
            }
        }
        if let lastActivity { dates.append(lastActivity.addingTimeInterval(sleepAfter)) }
        return dates.filter { $0 > now }.min()
    }

    public mutating func removeAll() {
        sessions.removeAll()
    }

    static func failureMessage(_ reason: String?) -> String {
        switch reason {
        case "rate_limit": L10n.t("Limite de uso atingido", "Usage limit reached")
        case "authentication_failed": L10n.t("Falha de autenticação", "Authentication failed")
        case "billing_error": L10n.t("Problema de cobrança", "Billing problem")
        case "server_error": L10n.t("Erro no servidor", "Server error")
        case "max_output_tokens": L10n.t("Resposta longa demais", "Response too long")
        default: L10n.t("A sessão terminou com erro", "The session ended with an error")
        }
    }
}

/// O que um evento significa para o resto do app.
public enum AgentTransition: Equatable, Sendable {
    case none, needsAttention, finished, failed
}
