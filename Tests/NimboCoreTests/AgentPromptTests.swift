import Foundation
import Testing
@testable import NimboCore

@Suite("Agentes: perguntas e decisões")
struct AgentPromptTests {
    let t0 = Date(timeIntervalSince1970: 2_000_000)

    func parsed(_ json: [String: Any], agent: AgentKind = .claude) -> AgentEvent {
        let data = try! JSONSerialization.data(withJSONObject: json)
        return AgentEvent.parse(body: data, agent: agent, event: nil)!
    }

    func wrapUp(ask: String?, session: String = "s1", extra: [String: Any] = [:]) -> AgentEvent {
        var input: [String: Any] = ["recap": "Feito.", "actions": [["label": "Sim, abrir o PR"], ["label": "Ajustar mais"]]]
        if let ask { input["ask"] = ask }
        var json: [String: Any] = ["hook_event_name": "PreToolUse", "session_id": session, "cwd": "/x/Nimbo",
                                   "tool_name": AgentPromptInfo.wrapUpTool, "tool_input": input]
        json.merge(extra) { $1 }
        return parsed(json)
    }

    @Test("wrap_up com pergunta pede atenção e mostra as opções")
    func wrapUpAsk() {
        var tracker = AgentTracker()
        tracker.apply(parsed(["hook_event_name": "UserPromptSubmit", "session_id": "s1"]), at: t0)
        let transition = tracker.apply(wrapUp(ask: "Aparece certo na notch recolhida?"), at: t0)
        #expect(transition == .needsAttention)
        #expect(tracker.mood(at: t0) == .attention)
        let prompt = tracker.pendingPrompts.first?.prompt
        #expect(prompt?.message == "Aparece certo na notch recolhida?")
        #expect(prompt?.options == ["Sim, abrir o PR", "Ajustar mais"])
        #expect(prompt?.kind == .nextStep)
    }

    @Test("Stop depois da pergunta continua esperando; o próximo prompt limpa")
    func stopKeepsPrompt() {
        var tracker = AgentTracker()
        tracker.apply(wrapUp(ask: "Abrir o PR?"), at: t0)
        let stop = tracker.apply(parsed(["hook_event_name": "Stop", "session_id": "s1"]), at: t0)
        #expect(stop == .finished)
        #expect(tracker.pendingPrompts.count == 1)
        #expect(tracker.mood(at: t0) == .attention)
        tracker.tick(at: t0.addingTimeInterval(60))
        #expect(tracker.pendingPrompts.count == 1)
        tracker.apply(parsed(["hook_event_name": "UserPromptSubmit", "session_id": "s1"]), at: t0)
        #expect(tracker.pendingPrompts.isEmpty)
        #expect(tracker.mood(at: t0) == .thinking)
    }

    @Test("wrap_up só com resumo e outras ferramentas limpam o aviso")
    func clearing() {
        var tracker = AgentTracker()
        tracker.apply(wrapUp(ask: "Abrir o PR?"), at: t0)
        tracker.apply(wrapUp(ask: nil), at: t0)
        #expect(tracker.pendingPrompts.isEmpty)
        #expect(tracker.dominantActivity == .working(tool: ""))
        tracker.apply(wrapUp(ask: "De novo?"), at: t0)
        tracker.apply(parsed(["hook_event_name": "PreToolUse", "session_id": "s1", "tool_name": "Bash"]), at: t0)
        #expect(tracker.pendingPrompts.isEmpty)
    }

    @Test("Fork de sugestão (agent_id sem agent_type) é ignorado")
    func phantomFork() {
        var tracker = AgentTracker()
        tracker.apply(wrapUp(ask: "Abrir o PR?"), at: t0)
        let fork = parsed(["hook_event_name": "PreToolUse", "session_id": "s1", "tool_name": "Read", "agent_id": "a1"])
        #expect(fork.isPhantomFork)
        #expect(tracker.apply(fork, at: t0) == .none)
        #expect(tracker.pendingPrompts.count == 1)
        let real = parsed(["hook_event_name": "PreToolUse", "session_id": "s1", "tool_name": "Read",
                           "agent_id": "a1", "agent_type": "Explore"])
        #expect(!real.isPhantomFork)
    }

    @Test("Dispensar esconde o aviso e o mascote volta a aguardar")
    func dismiss() {
        var tracker = AgentTracker()
        tracker.apply(wrapUp(ask: "Abrir o PR?"), at: t0)
        tracker.dismissPrompt(sessionKey: "claude:s1", at: t0)
        #expect(tracker.pendingPrompts.isEmpty)
        #expect(tracker.dominantActivity == .idle)
    }

    @Test("Notificação de input mostra a mensagem do agente")
    func needsInput() {
        var tracker = AgentTracker()
        let transition = tracker.apply(parsed(["hook_event_name": "Notification", "session_id": "s1",
                                               "notification_type": "elicitation_dialog",
                                               "message": "Qual token usar?"]), at: t0)
        #expect(transition == .needsAttention)
        #expect(tracker.pendingPrompts.first?.prompt?.message == "Qual token usar?")
        #expect(tracker.pendingPrompts.first?.prompt?.kind == .needsInput)
    }

    @Test("Perguntas do AskUserQuestion são lidas e respondidas no formato do Claude Code")
    func askUserQuestion() throws {
        let input: [String: Any] = ["questions": [
            ["question": "Qual banco?", "header": "Banco", "multiSelect": false,
             "options": [["label": "Postgres", "description": "Relacional"], ["label": "SQLite"]]],
            ["question": "Quais extras?", "header": "Extras", "multiSelect": true,
             "options": [["label": "Cache"], ["label": "Fila"]]],
        ]]
        let questions = try #require(AgentQuestion.parse(toolInput: input))
        #expect(questions.count == 2)
        #expect(questions[0].options.map(\.label) == ["Postgres", "SQLite"])
        #expect(questions[0].options[0].detail == "Relacional")
        #expect(questions[1].multiSelect)

        #expect(AgentQuestion.answeredInput(input, answers: ["Qual banco?": "SQLite"]) == nil)
        let answered = try #require(AgentQuestion.answeredInput(input, answers: ["Qual banco?": "SQLite",
                                                                                 "Quais extras?": "Cache, Fila"]))
        #expect(answered["answers"] as? [String: String] == ["Qual banco?": "SQLite", "Quais extras?": "Cache, Fila"])
        #expect((answered["questions"] as? [[String: Any]])?.count == 2)

        let body = PermissionSummary.allowBody(updatedInput: answered)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let output = try #require(json["hookSpecificOutput"] as? [String: Any])
        let decision = try #require(output["decision"] as? [String: Any])
        #expect(output["hookEventName"] as? String == "PermissionRequest")
        #expect(decision["behavior"] as? String == "allow")
        #expect((decision["updatedInput"] as? [String: Any])?["answers"] != nil)
    }

    @Test("Formato inesperado não é respondido")
    func malformedQuestions() {
        #expect(AgentQuestion.parse(toolInput: [:]) == nil)
        #expect(AgentQuestion.parse(toolInput: ["questions": [["header": "x"]]]) == nil)
    }
}

@Suite("Agentes: eventos fora de ordem")
struct AgentOrderingTests {
    let t0 = Date(timeIntervalSince1970: 3_000_000)

    func parsed(_ json: [String: Any]) -> AgentEvent {
        var body = json
        body["session_id"] = body["session_id"] ?? "s1"
        let data = try! JSONSerialization.data(withJSONObject: body)
        return AgentEvent.parse(body: data, agent: .claude, event: nil)!
    }

    @Test("Fim do wrap_up depois da pergunta não volta a pensar")
    func postToolUseAfterAsk() {
        var tracker = AgentTracker()
        tracker.apply(parsed(["hook_event_name": "UserPromptSubmit"]), at: t0)
        tracker.apply(parsed(["hook_event_name": "PreToolUse", "tool_name": AgentPromptInfo.wrapUpTool,
                              "tool_input": ["recap": "ok", "ask": "Abrir o PR?"]]), at: t0)
        tracker.apply(parsed(["hook_event_name": "PostToolUse", "tool_name": AgentPromptInfo.wrapUpTool]), at: t0)
        tracker.apply(parsed(["hook_event_name": "Stop"]), at: t0)
        #expect(tracker.mood(at: t0) == .attention)
        #expect(tracker.dominantActivity?.isBusy == false)
    }

    @Test("Fim do wrap_up só com resumo termina em concluído")
    func recapOnly() {
        var tracker = AgentTracker()
        tracker.apply(parsed(["hook_event_name": "UserPromptSubmit"]), at: t0)
        tracker.apply(parsed(["hook_event_name": "PreToolUse", "tool_name": AgentPromptInfo.wrapUpTool,
                              "tool_input": ["recap": "ok"]]), at: t0)
        tracker.apply(parsed(["hook_event_name": "PostToolUse", "tool_name": AgentPromptInfo.wrapUpTool]), at: t0)
        tracker.apply(parsed(["hook_event_name": "Stop"]), at: t0)
        #expect(tracker.dominantActivity == .done)
        tracker.tick(at: t0.addingTimeInterval(AgentTracker.doneDuration))
        #expect(tracker.dominantActivity == .idle)
    }

    @Test("Eventos atrasados depois do Stop não reacendem a sessão")
    func lateEvents() {
        var tracker = AgentTracker()
        tracker.apply(parsed(["hook_event_name": "UserPromptSubmit"]), at: t0)
        tracker.apply(parsed(["hook_event_name": "PreToolUse", "tool_name": "Bash"]), at: t0)
        tracker.apply(parsed(["hook_event_name": "Stop"]), at: t0)
        for name in ["PostToolUse", "PostToolUseFailure", "SubagentStop", "PostCompact"] {
            tracker.apply(parsed(["hook_event_name": name, "tool_name": "Bash"]), at: t0)
        }
        #expect(tracker.dominantActivity == .done)
        tracker.tick(at: t0.addingTimeInterval(AgentTracker.doneDuration))
        #expect(tracker.mood(at: t0.addingTimeInterval(AgentTracker.doneDuration)) == .idle)
    }

    @Test("idle_prompt encerra uma sessão interrompida que ficou pensando")
    func idlePromptAfterInterrupt() {
        var tracker = AgentTracker()
        tracker.apply(parsed(["hook_event_name": "UserPromptSubmit"]), at: t0)
        #expect(tracker.dominantActivity == .thinking)
        tracker.apply(parsed(["hook_event_name": "Notification", "notification_type": "idle_prompt"]), at: t0)
        #expect(tracker.dominantActivity == .idle)
    }
}
