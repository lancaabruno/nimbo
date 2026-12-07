import AppKit
import Darwin
import NimboCore

/// Liga e desliga os hooks do Nimbo nas configurações do Claude Code e do Codex.
/// Só age quando o usuário pede, guarda uma cópia do arquivo antes de alterar e
/// nunca toca nos hooks de outros apps.
enum AgentHookSetup {
    enum SetupError: LocalizedError {
        case unreadable(String)
        case writeFailed(String)

        var errorDescription: String? {
            switch self {
            case .unreadable(let path): L10n.t("Não consegui ler \(path). O arquivo não foi alterado.", "Couldn't read \(path). The file wasn't changed.")
            case .writeFailed(let path): L10n.t("Não consegui salvar \(path).", "Couldn't save \(path).")
            }
        }
    }

    static var scriptURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Nimbo", isDirectory: true).appendingPathComponent(AgentHookConfig.scriptName)
    }

    static func configURL(for agent: AgentKind) -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch agent {
        case .claude: return home.appendingPathComponent(".claude/settings.json")
        case .codex: return home.appendingPathComponent(".codex/hooks.json")
        }
    }

    /// O agente parece instalado neste Mac (a pasta de configuração existe).
    static func isAgentPresent(_ agent: AgentKind) -> Bool {
        FileManager.default.fileExists(atPath: configURL(for: agent).deletingLastPathComponent().path)
    }

    /// O Codex só roda hooks com `[features] hooks = true` no config.toml.
    static var codexHooksEnabled: Bool {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/config.toml")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return false }
        var inFeatures = false
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { inFeatures = line == "[features]"; continue }
            if inFeatures, line.replacingOccurrences(of: " ", with: "").hasPrefix("hooks=true") { return true }
        }
        return false
    }

    static func status(_ agent: AgentKind) -> AgentHookConfig.Status {
        guard let root = try? read(configURL(for: agent)) else { return .notInstalled }
        let status = AgentHookConfig.status(of: root, agent: agent, scriptPath: scriptURL.path)
        // Sem o script os hooks não funcionam: trate como incompletos.
        if status == .installed, !FileManager.default.isExecutableFile(atPath: scriptURL.path) { return .partial }
        return status
    }

    static func install(_ agent: AgentKind) throws {
        try writeScript()
        let url = configURL(for: agent)
        let root = try read(url)
        try backup(url)
        try write(AgentHookConfig.installing(into: root, agent: agent, scriptPath: scriptURL.path), to: url)
    }

    static func uninstall(_ agent: AgentKind) throws {
        let url = configURL(for: agent)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let root = try read(url)
        try backup(url)
        try write(AgentHookConfig.removing(from: root), to: url)
    }

    /// Mantém o script atualizado quando o Nimbo muda de versão.
    static func refreshScriptIfInstalled() {
        guard FileManager.default.fileExists(atPath: scriptURL.path) else { return }
        try? writeScript()
    }

    private static func writeScript() throws {
        let url = scriptURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = Data(AgentHookConfig.scriptContents.utf8)
        if (try? Data(contentsOf: url)) != data { try data.write(to: url, options: .atomic) }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    private static func read(_ url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let data = try Data(contentsOf: url)
        if data.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }) { return [:] }
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw SetupError.unreadable(url.path)
        }
        return root
    }

    private static func backup(_ url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let copy = url.appendingPathExtension("nimbo-backup")
        try? FileManager.default.removeItem(at: copy)
        try FileManager.default.copyItem(at: url, to: copy)
    }

    private static func write(_ root: [String: Any], to url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            try (data + Data("\n".utf8)).write(to: url, options: .atomic)
        } catch {
            throw SetupError.writeFailed(url.path)
        }
    }
}

/// Leva ao terminal (ou editor) onde a sessão do agente está rodando.
enum TerminalFocus {
    /// Sobe pela árvore de processos a partir do agente até achar um app com janela.
    @MainActor @discardableResult
    static func activate(processID: Int32?) -> Bool {
        var pid = processID ?? 0
        var steps = 0
        while pid > 1, steps < 32 {
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
                return app.activate()
            }
            pid = parent(of: pid)
            steps += 1
        }
        return false
    }

    private static func parent(of pid: Int32) -> Int32 {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return 0 }
        return info.kp_eproc.e_ppid
    }
}
