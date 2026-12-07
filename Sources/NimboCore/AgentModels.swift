import Foundation

/// Agentes de código que o Nimbo acompanha pelos hooks oficiais.
public enum AgentKind: String, CaseIterable, Codable, Sendable {
    case claude, codex

    public var displayName: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        }
    }
}

/// O que um agente está fazendo agora. A ordem de `priority` decide o humor do mascote
/// quando há várias sessões: quem pede atenção vence quem só está pensando.
public enum AgentActivity: Equatable, Sendable {
    case idle
    case thinking
    case working(tool: String)
    case subagents(count: Int)
    case compacting
    case waiting(reason: String)
    case error(message: String)
    case done

    public var priority: Int {
        switch self {
        case .waiting: 6
        case .error: 5
        case .subagents: 4
        case .working: 3
        case .compacting: 2
        case .thinking: 2
        case .done: 1
        case .idle: 0
        }
    }

    public var label: String {
        switch self {
        case .idle: L10n.t("Aguardando você", "Waiting for you")
        case .thinking: L10n.t("Pensando", "Thinking")
        case .working(let tool): tool.isEmpty ? L10n.t("Trabalhando", "Working") : L10n.t("Usando \(tool)", "Using \(tool)")
        case .subagents(let count): count == 1 ? L10n.t("1 subagente", "1 subagent") : L10n.t("\(count) subagentes", "\(count) subagents")
        case .compacting: L10n.t("Compactando o contexto", "Compacting context")
        case .waiting(let reason): reason
        case .error(let message): message
        case .done: L10n.t("Concluído", "Done")
        }
    }

    /// Estados que mostram que o agente está ocupado (o mascote anima na notch).
    public var isBusy: Bool {
        switch self {
        case .thinking, .working, .subagents, .compacting: true
        default: false
        }
    }
}

/// Um evento de hook já interpretado.
public struct AgentEvent: Equatable, Sendable {
    public var agent: AgentKind
    public var name: String
    public var sessionID: String
    public var cwd: String?
    public var title: String?
    public var toolName: String?
    public var notificationType: String?
    public var message: String?
    public var isInterrupt: Bool
    public var processID: Int32?
    /// Aviso de "precisa de você" que este evento mostra ou limpa.
    public var prompt: AgentPromptInfo.PromptChange
    /// Fork interno do Claude (sugestão de prompt): tem agent_id sem agent_type e não é uma sessão real.
    public var isPhantomFork: Bool

    public init(agent: AgentKind, name: String, sessionID: String, cwd: String? = nil, title: String? = nil,
                toolName: String? = nil, notificationType: String? = nil, message: String? = nil,
                isInterrupt: Bool = false, processID: Int32? = nil,
                prompt: AgentPromptInfo.PromptChange = .keep, isPhantomFork: Bool = false) {
        self.agent = agent
        self.name = name
        self.sessionID = sessionID
        self.cwd = cwd
        self.title = title
        self.toolName = toolName
        self.notificationType = notificationType
        self.message = message
        self.isInterrupt = isInterrupt
        self.processID = processID
        self.prompt = prompt
        self.isPhantomFork = isPhantomFork
    }

    /// Lê o JSON enviado pelo hook. O nome do evento da URL vale quando o corpo não traz um.
    public static func parse(body: Data, agent: AgentKind, event: String?, processID: Int32? = nil) -> AgentEvent? {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        guard let name = (json["hook_event_name"] as? String) ?? event, !name.isEmpty else { return nil }
        let session = (json["session_id"] as? String) ?? (json["thread_id"] as? String)
            ?? (json["cwd"] as? String).map { "cwd:\($0)" } ?? "\(agent.rawValue):default"
        return AgentEvent(
            agent: agent, name: name, sessionID: session,
            cwd: json["cwd"] as? String,
            title: (json["session_title"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            toolName: json["tool_name"] as? String,
            notificationType: json["notification_type"] as? String,
            message: (json["message"] as? String) ?? (json["error"] as? String),
            isInterrupt: json["is_interrupt"] as? Bool ?? false,
            processID: processID,
            prompt: AgentPromptInfo.change(for: name, json: json),
            isPhantomFork: json["agent_id"] is String && json["agent_type"] == nil
        )
    }
}

/// Uma sessão de agente acompanhada pelo Nimbo.
public struct AgentSession: Identifiable, Equatable, Sendable {
    public var id: String { "\(agent.rawValue):\(sessionID)" }
    public let agent: AgentKind
    public let sessionID: String
    public var cwd: String?
    public var title: String?
    public var activity: AgentActivity = .idle
    public var subagents = 0
    public var processID: Int32?
    /// Pergunta ou próximo passo que o agente espera de você (só respondível no app dele).
    public var prompt: AgentPromptInfo?
    public var startedAt: Date
    public var activitySince: Date
    public var lastEvent: Date

    public init(agent: AgentKind, sessionID: String, at date: Date) {
        self.agent = agent
        self.sessionID = sessionID
        startedAt = date
        activitySince = date
        lastEvent = date
    }

    /// Nome curto para a lista: título da sessão ou pasta do projeto.
    public var displayName: String {
        if let title, !title.isEmpty { return title }
        if let cwd, !cwd.isEmpty {
            let name = (cwd as NSString).lastPathComponent
            return name.isEmpty ? cwd : name
        }
        return agent.displayName
    }
}

/// Resumo de um pedido de permissão para o card da notch.
public struct PermissionSummary: Equatable, Sendable {
    public let tool: String
    public let detail: String

    public static func make(from body: Data) -> PermissionSummary {
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let tool = (json["tool_name"] as? String) ?? L10n.t("Ferramenta", "Tool")
        let input = json["tool_input"] as? [String: Any] ?? [:]
        let detail: String
        if let command = input["command"] as? String {
            detail = command
        } else if let path = (input["file_path"] as? String) ?? (input["path"] as? String) ?? (input["notebook_path"] as? String) {
            detail = path
        } else if let plan = input["plan"] as? String {
            detail = plan
        } else if let url = input["url"] as? String {
            detail = url
        } else if let description = (json["description"] as? String) ?? (input["description"] as? String) {
            detail = description
        } else if !input.isEmpty,
                  let data = try? JSONSerialization.data(withJSONObject: input, options: [.sortedKeys, .withoutEscapingSlashes]),
                  let text = String(data: data, encoding: .utf8) {
            detail = text
        } else {
            detail = ""
        }
        let trimmed = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        return PermissionSummary(tool: tool, detail: trimmed.count > 400 ? String(trimmed.prefix(400)) + "…" : trimmed)
    }

    /// Corpo de resposta do hook. `nil` devolve a decisão ao terminal do agente.
    public static func responseBody(allow: Bool?) -> Data {
        guard let allow else { return Data() }
        var decision: [String: Any] = ["behavior": allow ? "allow" : "deny"]
        if !allow { decision["message"] = L10n.t("Negado pelo usuário no Nimbo.", "Denied by the user in Nimbo.") }
        let output: [String: Any] = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]]
        return (try? JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])) ?? Data()
    }
}
