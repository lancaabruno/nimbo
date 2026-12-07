import Foundation

/// Uma pergunta de múltipla escolha feita pelo agente (ferramenta AskUserQuestion do Claude Code).
public struct AgentQuestion: Equatable, Sendable, Identifiable {
    public struct Option: Equatable, Sendable, Identifiable {
        public var id: String { label }
        public let label: String
        public let detail: String
    }

    public var id: String { question }
    public let question: String
    public let header: String
    public let options: [Option]
    public let multiSelect: Bool

    /// Lê as perguntas do `tool_input`. Retorna nil se o formato não for o esperado
    /// (aí o pedido volta ao terminal, para nunca responder algo que não entendemos).
    public static func parse(toolInput: [String: Any]) -> [AgentQuestion]? {
        guard let raw = toolInput["questions"] as? [[String: Any]], !raw.isEmpty, raw.count <= 8 else { return nil }
        var questions: [AgentQuestion] = []
        for item in raw {
            guard let text = item["question"] as? String, !text.isEmpty else { return nil }
            let options = (item["options"] as? [[String: Any]] ?? []).compactMap { option -> Option? in
                guard let label = option["label"] as? String, !label.isEmpty else { return nil }
                return Option(label: label, detail: option["description"] as? String ?? "")
            }
            questions.append(AgentQuestion(question: text, header: item["header"] as? String ?? "",
                                           options: options, multiSelect: item["multiSelect"] as? Bool ?? false))
        }
        return questions
    }

    /// `tool_input` com as respostas, no formato que o Claude Code aplica ao permitir.
    /// Cada pergunta precisa de uma resposta não vazia; senão retorna nil.
    public static func answeredInput(_ toolInput: [String: Any], answers: [String: String]) -> [String: Any]? {
        guard let questions = parse(toolInput: toolInput) else { return nil }
        var normalized: [String: String] = [:]
        for question in questions {
            guard let answer = answers[question.question]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !answer.isEmpty else { return nil }
            normalized[question.question] = answer
        }
        var input = toolInput
        input["answers"] = normalized
        return input
    }
}

/// Algo que o agente espera de você mas que só pode ser respondido no próprio app/terminal.
public struct AgentPromptInfo: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case nextStep, needsInput }
    public let kind: Kind
    public let message: String
    public let options: [String]

    /// Ferramenta do app Claude que desenha a caixa de próximo passo no fim do turno.
    public static let wrapUpTool = "mcp__ccd_turn__wrap_up"

    /// Interpreta um evento de hook: mostrar um aviso, limpá-lo ou não mexer.
    public static func change(for event: String, json: [String: Any]) -> PromptChange {
        switch event {
        case "PreToolUse":
            guard json["tool_name"] as? String == wrapUpTool else { return .clear }
            let input = json["tool_input"] as? [String: Any] ?? [:]
            guard let ask = clamp(input["ask"] as? String, 300) else { return .clear }
            let actions = (input["actions"] as? [[String: Any]] ?? []).prefix(4).compactMap { clamp($0["label"] as? String, 60) }
            return .show(AgentPromptInfo(kind: .nextStep, message: ask, options: actions))
        case "UserPromptSubmit", "SessionEnd", "SubagentStart":
            return .clear
        case "Elicitation":
            let message = clamp(json["message"] as? String, 300) ?? L10n.t("O agente precisa de uma resposta sua.", "The agent needs an answer from you.")
            return .show(AgentPromptInfo(kind: .needsInput, message: message, options: []))
        case "Notification":
            switch json["notification_type"] as? String {
            case "agent_needs_input", "elicitation_dialog", "elicitation_url_dialog":
                let message = clamp(json["message"] as? String, 300) ?? L10n.t("O agente precisa de uma resposta sua.", "The agent needs an answer from you.")
                return .show(AgentPromptInfo(kind: .needsInput, message: message, options: []))
            case "elicitation_complete", "elicitation_response":
                return .clear
            default:
                return .keep
            }
        default:
            return .keep
        }
    }

    public enum PromptChange: Equatable, Sendable {
        case keep, clear
        case show(AgentPromptInfo)
    }

    static func clamp(_ value: String?, _ limit: Int) -> String? {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text.count > limit ? String(text.prefix(limit - 1)) + "…" : text
    }
}

extension PermissionSummary {
    /// Resposta de permitir com `updatedInput` (perguntas respondidas, plano aprovado).
    public static func allowBody(updatedInput: [String: Any]) -> Data {
        let output: [String: Any] = ["hookSpecificOutput": [
            "hookEventName": "PermissionRequest",
            "decision": ["behavior": "allow", "updatedInput": updatedInput],
        ]]
        return (try? JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])) ?? Data()
    }

    /// Resposta de negar com uma mensagem para o agente (ex.: "continue planejando").
    public static func denyBody(message: String) -> Data {
        let output: [String: Any] = ["hookSpecificOutput": [
            "hookEventName": "PermissionRequest",
            "decision": ["behavior": "deny", "message": message],
        ]]
        return (try? JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])) ?? Data()
    }
}
