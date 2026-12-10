import Foundation

/// Hooks que o Nimbo registra em `~/.claude/settings.json` e `~/.codex/hooks.json`.
/// Cada hook chama um script curto que envia o JSON do evento ao servidor local do Nimbo.
public enum AgentHookConfig {
    public static let port: UInt16 = 48233
    /// Nome do script que os hooks chamam; também identifica os hooks do Nimbo.
    public static let scriptName = "nimbo-hook.sh"
    public static let marker = scriptName

    /// Script instalado em Application Support/Nimbo. Recebe o JSON do evento no stdin.
    public static let scriptContents = """
        #!/bin/sh
        # Nimbo: envia o evento do agente ao servidor local do Nimbo.
        # Com o Nimbo fechado o curl falha em silêncio e o agente segue normalmente.
        agent="$1"
        event="$2"
        url="http://127.0.0.1:\(port)/hook?agent=$agent&event=$event"
        if [ "$event" = "PermissionRequest" ]; then
          # A decisão sai no stdout; resposta vazia devolve a escolha ao terminal.
          curl -s -m \(permissionTimeout - 5) -H 'Content-Type: application/json' -H "X-Nimbo-PPID: $PPID" --data-binary @- "$url" 2>/dev/null
        else
          curl -s -m 2 -H 'Content-Type: application/json' -H "X-Nimbo-PPID: $PPID" --data-binary @- "$url" >/dev/null 2>&1
        fi
        exit 0

        """

    public static let claudeEvents = [
        "SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure",
        "Stop", "StopFailure", "SubagentStart", "SubagentStop", "Notification", "PreCompact", "PostCompact",
        "PermissionRequest",
    ]
    public static let codexEvents = [
        "SessionStart", "SessionEnd", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PreCompact", "PostCompact",
        "Stop", "Interrupt", "PermissionRequest",
    ]

    public static func events(for agent: AgentKind) -> [String] {
        agent == .claude ? claudeEvents : codexEvents
    }

    /// Pedidos de permissão esperam a resposta; os demais eventos só avisam.
    public static let permissionTimeout = 600

    /// Só o `curl` do script fala com o servidor. Um site aberto no navegador também alcança
    /// 127.0.0.1, mas o navegador sempre manda `Origin` (e `Sec-Fetch-*`) num POST, põe o nome do
    /// site no `Host` quando o DNS dele aponta para 127.0.0.1, e não manda JSON a outro endereço
    /// sem antes uma consulta (preflight) que o servidor não atende. Qualquer um desses sinais recusa.
    public static func acceptsRequest(headers: [String: String], port: UInt16 = port) -> Bool {
        guard headers["origin"] == nil, headers["sec-fetch-site"] == nil, headers["sec-fetch-mode"] == nil,
              let host = headers["host"]?.lowercased(),
              host == "127.0.0.1:\(port)" || host == "localhost:\(port)" else { return false }
        return headers["content-type"]?.lowercased().hasPrefix("application/json") == true
    }

    public static func command(agent: AgentKind, event: String, scriptPath: String) -> String {
        "/bin/sh \"\(scriptPath)\" \(agent.rawValue) \(event)"
    }

    static func hook(agent: AgentKind, event: String, scriptPath: String) -> [String: Any] {
        var hook: [String: Any] = ["type": "command", "command": command(agent: agent, event: event, scriptPath: scriptPath)]
        if event == "PermissionRequest" {
            hook["timeout"] = permissionTimeout
        } else {
            hook["timeout"] = 5
            // O Claude Code não espera hooks assíncronos; o Codex ignora o campo.
            if agent == .claude { hook["async"] = true }
        }
        return hook
    }

    /// Estado dos hooks do Nimbo numa configuração.
    public enum Status: Equatable, Sendable {
        case notInstalled
        case partial
        case installed
    }

    public static func status(of root: [String: Any], agent: AgentKind, scriptPath: String) -> Status {
        let hooks = root["hooks"] as? [String: Any] ?? [:]
        let wanted = events(for: agent)
        let present = wanted.filter { event in
            guard let entries = hooks[event] as? [[String: Any]] else { return false }
            return entries.contains { entry in
                (entry["hooks"] as? [[String: Any]] ?? []).contains { ($0["command"] as? String) == command(agent: agent, event: event, scriptPath: scriptPath) }
            }
        }
        if present.isEmpty { return isMarked(root) ? .partial : .notInstalled }
        return present.count == wanted.count ? .installed : .partial
    }

    private static func isMarked(_ root: [String: Any]) -> Bool {
        let hooks = root["hooks"] as? [String: Any] ?? [:]
        return hooks.values.contains { value in
            (value as? [[String: Any]] ?? []).contains { entry in
                (entry["hooks"] as? [[String: Any]] ?? []).contains { ($0["command"] as? String)?.contains(marker) == true }
            }
        }
    }

    /// Remove os hooks do Nimbo e acrescenta os atuais. Os hooks de outros apps ficam intactos.
    public static func installing(into root: [String: Any], agent: AgentKind, scriptPath: String) -> [String: Any] {
        var result = removing(from: root)
        var hooks = result["hooks"] as? [String: Any] ?? [:]
        for event in events(for: agent) {
            var entries = hooks[event] as? [[String: Any]] ?? []
            var entry: [String: Any] = ["hooks": [hook(agent: agent, event: event, scriptPath: scriptPath)]]
            if agent == .claude { entry["matcher"] = "" }
            entries.append(entry)
            hooks[event] = entries
        }
        result["hooks"] = hooks
        return result
    }

    /// Tira apenas os hooks do Nimbo. Eventos que ficam vazios são removidos.
    public static func removing(from root: [String: Any]) -> [String: Any] {
        var result = root
        guard var hooks = root["hooks"] as? [String: Any] else { return root }
        for (event, value) in hooks {
            guard let entries = value as? [[String: Any]] else { continue }
            var kept: [[String: Any]] = []
            for var entry in entries {
                guard let handlers = entry["hooks"] as? [[String: Any]] else { kept.append(entry); continue }
                let others = handlers.filter { ($0["command"] as? String)?.contains(marker) != true }
                if others.count == handlers.count { kept.append(entry); continue }
                if others.isEmpty { continue }
                entry["hooks"] = others
                kept.append(entry)
            }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        result["hooks"] = hooks.isEmpty ? nil : hooks
        return result
    }
}
