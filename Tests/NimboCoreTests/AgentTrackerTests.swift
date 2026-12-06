import Foundation
import Testing
@testable import NimboCore

@Suite("Agentes: estados das sessões")
struct AgentTrackerTests {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func event(_ name: String, _ session: String = "s1", agent: AgentKind = .claude, tool: String? = nil,
               notification: String? = nil, interrupt: Bool = false) -> AgentEvent {
        AgentEvent(agent: agent, name: name, sessionID: session, cwd: "/Users/x/projetos/nimbo",
                   toolName: tool, notificationType: notification, isInterrupt: interrupt)
    }

    @Test("Prompt pensa, ferramenta trabalha, fim comemora e volta a aguardar")
    func basicFlow() {
        var tracker = AgentTracker()
        tracker.apply(event("UserPromptSubmit"), at: t0)
        #expect(tracker.mood(at: t0) == .thinking)
        tracker.apply(event("PreToolUse", tool: "Bash"), at: t0)
        #expect(tracker.dominantActivity == .working(tool: "Bash"))
        #expect(tracker.mood(at: t0) == .typing)
        tracker.apply(event("PostToolUse", tool: "Bash"), at: t0)
        #expect(tracker.dominantActivity == .thinking)
        let finished = tracker.apply(event("Stop"), at: t0)
        #expect(finished == .finished)
        #expect(tracker.mood(at: t0) == .happy)
        let changed = tracker.tick(at: t0.addingTimeInterval(AgentTracker.doneDuration))
        #expect(changed)
        #expect(tracker.dominantActivity == .idle)
    }

    @Test("Subagentes contam para cima e para baixo")
    func subagents() {
        var tracker = AgentTracker()
        tracker.apply(event("UserPromptSubmit"), at: t0)
        tracker.apply(event("SubagentStart"), at: t0)
        tracker.apply(event("SubagentStart"), at: t0)
        #expect(tracker.mood(at: t0) == .juggling(2))
        tracker.apply(event("PreToolUse", tool: "Read"), at: t0)
        #expect(tracker.dominantActivity == .subagents(count: 2))
        tracker.apply(event("SubagentStop"), at: t0)
        tracker.apply(event("SubagentStop"), at: t0)
        #expect(tracker.dominantActivity == .thinking)
    }

    @Test("Quem pede permissão vence as outras sessões")
    func attentionWins() {
        var tracker = AgentTracker()
        tracker.apply(event("PreToolUse", "a", tool: "Edit"), at: t0)
        let transition = tracker.apply(event("PermissionRequest", "b", agent: .codex, tool: "Bash"), at: t0)
        #expect(transition == .needsAttention)
        #expect(tracker.mood(at: t0) == .attention)
        #expect(tracker.orderedSessions.first?.agent == .codex)
        tracker.resolvePermission(sessionKey: "codex:b", at: t0)
        #expect(tracker.mood(at: t0) == .typing)
    }

    @Test("Notificação de permissão no terminal também pede atenção")
    func notificationPrompt() {
        var tracker = AgentTracker()
        let transition = tracker.apply(event("Notification", notification: "permission_prompt"), at: t0)
        #expect(transition == .needsAttention)
        #expect(tracker.mood(at: t0) == .attention)
    }

    @Test("Interromper uma ferramenta volta a aguardar")
    func interrupt() {
        var tracker = AgentTracker()
        tracker.apply(event("PreToolUse", tool: "Bash"), at: t0)
        tracker.apply(event("PostToolUseFailure", tool: "Bash", interrupt: true), at: t0)
        #expect(tracker.dominantActivity == .idle)
    }

    @Test("Erro aparece e some sozinho")
    func failure() {
        var tracker = AgentTracker()
        let transition = tracker.apply(event("StopFailure"), at: t0)
        #expect(transition == .failed)
        #expect(tracker.mood(at: t0) == .error)
        tracker.tick(at: t0.addingTimeInterval(AgentTracker.errorDuration))
        #expect(tracker.dominantActivity == .idle)
    }

    @Test("Sem atividade o mascote adormece; um evento acorda")
    func sleep() {
        var tracker = AgentTracker(sleepAfter: 60)
        #expect(tracker.mood(at: t0) == .sleeping)
        tracker.apply(event("SessionStart"), at: t0)
        #expect(tracker.mood(at: t0.addingTimeInterval(30)) == .idle)
        #expect(tracker.mood(at: t0.addingTimeInterval(61)) == .sleeping)
        #expect(tracker.nextDeadline(after: t0) == t0.addingTimeInterval(60))
    }

    @Test("SessionEnd remove; sessão esquecida sai da lista")
    func cleanup() {
        var tracker = AgentTracker()
        tracker.apply(event("SessionStart", "a"), at: t0)
        tracker.apply(event("SessionStart", "b"), at: t0)
        tracker.apply(event("SessionEnd", "a"), at: t0)
        #expect(tracker.sessions.count == 1)
        tracker.tick(at: t0.addingTimeInterval(AgentTracker.staleTimeout))
        #expect(tracker.sessions.isEmpty)
    }

    @Test("Sessão ocupada sem eventos por muito tempo para de animar")
    func busyTimeout() {
        var tracker = AgentTracker()
        tracker.apply(event("PreToolUse", tool: "Bash"), at: t0)
        tracker.tick(at: t0.addingTimeInterval(AgentTracker.busyTimeout))
        #expect(tracker.dominantActivity == .idle)
    }

    @Test("Nome da sessão: título ou pasta do projeto")
    func displayName() {
        var tracker = AgentTracker()
        tracker.apply(event("SessionStart"), at: t0)
        #expect(tracker.orderedSessions.first?.displayName == "nimbo")
        var titled = event("UserPromptSubmit")
        titled.title = "Corrigir login"
        tracker.apply(titled, at: t0)
        #expect(tracker.orderedSessions.first?.displayName == "Corrigir login")
    }

    @Test("Lê o JSON do hook; o nome da URL vale quando o corpo não traz")
    func parse() {
        let body = Data(#"{"session_id":"abc","cwd":"/tmp/x","hook_event_name":"PreToolUse","tool_name":"Bash"}"#.utf8)
        let parsed = AgentEvent.parse(body: body, agent: .claude, event: "Stop", processID: 42)
        #expect(parsed?.name == "PreToolUse")
        #expect(parsed?.toolName == "Bash")
        #expect(parsed?.processID == 42)
        let codex = AgentEvent.parse(body: Data(#"{"cwd":"/tmp/y"}"#.utf8), agent: .codex, event: "Stop")
        #expect(codex?.name == "Stop")
        #expect(codex?.sessionID == "cwd:/tmp/y")
        #expect(AgentEvent.parse(body: Data(), agent: .claude, event: nil) == nil)
    }

    @Test("Resumo da permissão mostra o comando ou o arquivo")
    func permissionSummary() {
        let bash = PermissionSummary.make(from: Data(#"{"tool_name":"Bash","tool_input":{"command":"npm test"}}"#.utf8))
        #expect(bash == PermissionSummary(tool: "Bash", detail: "npm test"))
        let edit = PermissionSummary.make(from: Data(#"{"tool_name":"Edit","tool_input":{"file_path":"/a/b.swift"}}"#.utf8))
        #expect(edit.detail == "/a/b.swift")
    }

    @Test("Resposta da permissão: permitir, negar ou devolver ao terminal")
    func permissionResponse() throws {
        #expect(PermissionSummary.responseBody(allow: nil).isEmpty)
        let allow = try JSONSerialization.jsonObject(with: PermissionSummary.responseBody(allow: true)) as? [String: Any]
        let output = allow?["hookSpecificOutput"] as? [String: Any]
        #expect(output?["hookEventName"] as? String == "PermissionRequest")
        #expect((output?["decision"] as? [String: Any])?["behavior"] as? String == "allow")
        let deny = try JSONSerialization.jsonObject(with: PermissionSummary.responseBody(allow: false)) as? [String: Any]
        let decision = (deny?["hookSpecificOutput"] as? [String: Any])?["decision"] as? [String: Any]
        #expect(decision?["behavior"] as? String == "deny")
        #expect(decision?["message"] != nil)
    }
}

@Suite("Agentes: HTTP local")
struct HTTPRequestTests {
    @Test("Requisição completa com corpo e query")
    func complete() {
        let raw = "POST /hook?agent=claude&event=Stop HTTP/1.1\r\nHost: x\r\nContent-Length: 2\r\nX-Nimbo-PPID: 99\r\n\r\n{}"
        guard case .complete(let request) = HTTPRequest.parse(Data(raw.utf8)) else { Issue.record("incompleta"); return }
        #expect(request.method == "POST")
        #expect(request.path == "/hook")
        #expect(request.query == ["agent": "claude", "event": "Stop"])
        #expect(request.headers["x-nimbo-ppid"] == "99")
        #expect(request.body == Data("{}".utf8))
    }

    @Test("Espera o corpo inteiro chegar")
    func incomplete() {
        #expect(HTTPRequest.parse(Data("POST /hook HTTP/1.1\r\nContent-Length: 10\r\n\r\n{}".utf8)) == .incomplete)
        #expect(HTTPRequest.parse(Data("POST /hook HTTP/1.1\r\n".utf8)) == .incomplete)
    }

    @Test("Recusa corpo grande demais")
    func tooLarge() {
        #expect(HTTPRequest.parse(Data("POST / HTTP/1.1\r\nContent-Length: 99999999\r\n\r\n".utf8)) == .invalid)
    }

    @Test("Resposta fecha a conexão e informa o tamanho")
    func response() {
        let text = String(data: HTTPRequest.response(status: 200, body: Data("{}".utf8)), encoding: .utf8) ?? ""
        #expect(text.hasPrefix("HTTP/1.1 200 OK\r\n"))
        #expect(text.contains("Content-Length: 2\r\n"))
        #expect(text.hasSuffix("\r\n\r\n{}"))
    }
}

@Suite("Agentes: hooks nas configurações")
struct AgentHookConfigTests {
    let script = "/Users/x/Library/Application Support/Nimbo/nimbo-hook.sh"

    @Test("Instala sem mexer nos hooks de outros apps e reinstala sem duplicar")
    func install() {
        let other: [String: Any] = ["type": "command", "command": "node other.js Stop"]
        let root: [String: Any] = ["model": "x", "hooks": ["Stop": [["matcher": "", "hooks": [other]]]]]
        #expect(AgentHookConfig.status(of: root, agent: .claude, scriptPath: script) == .notInstalled)
        let once = AgentHookConfig.installing(into: root, agent: .claude, scriptPath: script)
        let twice = AgentHookConfig.installing(into: once, agent: .claude, scriptPath: script)
        #expect(AgentHookConfig.status(of: twice, agent: .claude, scriptPath: script) == .installed)
        let stop = (twice["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]]
        #expect(stop?.count == 2)
        #expect(twice["model"] as? String == "x")
        let permission = ((twice["hooks"] as? [String: Any])?["PermissionRequest"] as? [[String: Any]])?.first?["hooks"] as? [[String: Any]]
        #expect(permission?.first?["timeout"] as? Int == AgentHookConfig.permissionTimeout)
        #expect(permission?.first?["async"] == nil)
    }

    @Test("Remover tira só os hooks do Nimbo")
    func remove() {
        let other: [String: Any] = ["type": "command", "command": "node other.js Stop"]
        let root: [String: Any] = ["hooks": ["Stop": [["matcher": "", "hooks": [other]]]]]
        let installed = AgentHookConfig.installing(into: root, agent: .claude, scriptPath: script)
        let removed = AgentHookConfig.removing(from: installed)
        let hooks = removed["hooks"] as? [String: Any]
        #expect(hooks?.keys.sorted() == ["Stop"])
        #expect(AgentHookConfig.status(of: removed, agent: .claude, scriptPath: script) == .notInstalled)
        #expect(AgentHookConfig.removing(from: AgentHookConfig.installing(into: [:], agent: .codex, scriptPath: script))["hooks"] == nil)
    }

    @Test("Codex sem matcher e sem async; script com caminho entre aspas")
    func codex() {
        let installed = AgentHookConfig.installing(into: [:], agent: .codex, scriptPath: script)
        let entry = ((installed["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])?.first
        #expect(entry?["matcher"] == nil)
        let hook = (entry?["hooks"] as? [[String: Any]])?.first
        #expect(hook?["async"] == nil)
        #expect(hook?["command"] as? String == "/bin/sh \"\(script)\" codex Stop")
    }

    @Test("Hooks antigos do Nimbo contam como instalação parcial")
    func partial() {
        let stale: [String: Any] = ["hooks": ["Stop": [["hooks": [["type": "command", "command": "/bin/sh \"/old/nimbo-hook.sh\" claude Stop"]]]]]]
        #expect(AgentHookConfig.status(of: stale, agent: .claude, scriptPath: script) == .partial)
    }
}
