import SwiftUI
import NimboCore

/// Aba Agentes: o mascote, pedidos de permissão e as sessões do Claude Code e do Codex.
struct AgentsView: View {
    var agents: AgentMonitor
    var compact: Bool
    var openSettings: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.notchPageSize) private var size

    private var hasDecision: Bool { agents.permissions.first != nil || agents.prompts.first?.prompt != nil }
    private static let compactRowHeight: CGFloat = 124

    var body: some View {
        if hasDecision {
            // A decisão vem primeiro. Com altura para os dois, o mascote e as sessões ficam embaixo;
            // senão a decisão fica sozinha (e, se for longa, rola sem barra).
            ViewThatFits(in: .vertical) {
                VStack(spacing: 8) {
                    DecisionCard(agents: agents)
                    row(height: Self.compactRowHeight).frame(height: Self.compactRowHeight)
                }
                ScrollView(.vertical) { DecisionCard(agents: agents) }
                    .scrollIndicators(.never)
            }
        } else {
            row(height: size.height)
        }
    }

    private func row(height: CGFloat) -> some View {
        HStack(spacing: 8) {
            mascotCard(height: height)
            sessionList
        }
    }

    private func mascotCard(height: CGFloat) -> some View {
        // O mascote cresce com a altura, deixando lugar para o status e o Não perturbe.
        VStack(spacing: 6) {
            IsolatedMascot(mood: agents.mood, size: min(compact ? 78 : 92, max(36, height - 72)),
                       animated: !reduceMotion, poked: agents.isPoked,
                       tracksPointer: agents.preferences.eyeTracking)
                .contentShape(Rectangle())
                .onTapGesture { agents.poke() }
                .help(L10n.t("Clique para cutucar", "Click to poke"))
            Text(agents.statusLine)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(agents.permissions.isEmpty ? Palette.muted : .orange)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
            Button {
                agents.setDoNotDisturb(!agents.preferences.doNotDisturb)
            } label: {
                Label(agents.preferences.doNotDisturb ? L10n.t("Não perturbe", "Do Not Disturb") : L10n.t("Avisos ligados", "Alerts on"),
                      systemImage: agents.preferences.doNotDisturb ? "moon.fill" : "bell")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(agents.preferences.doNotDisturb ? Palette.accent : Palette.muted)
            }
            .buttonStyle(.plain)
            .help(L10n.t("Não perturbe: sem sons, sem abrir a notch e permissões ficam no terminal", "Do Not Disturb: no sounds, the notch stays closed and permissions stay in the terminal"))
        }
        .padding(10)
        .frame(width: compact ? 128 : 150)
        .frame(maxHeight: .infinity)
        .panelCard(cornerRadius: 14)
    }

    @ViewBuilder private var sessionList: some View {
        if !agents.preferences.isEnabled {
            emptyState(icon: "powersleep", title: L10n.t("Agentes desligados", "Agents off"),
                       detail: L10n.t("Ligue em Ajustes → Agentes para acompanhar o Claude Code e o Codex.", "Turn on in Settings → Agents to track Claude Code and Codex."))
        } else if case .failed(let message) = agents.serverState {
            emptyState(icon: "exclamationmark.triangle", title: L10n.t("Servidor local parado", "Local server stopped"), detail: message)
        } else if agents.sessions.isEmpty {
            emptyState(icon: "sparkles", title: L10n.t("Nenhuma sessão agora", "No sessions right now"),
                       detail: agents.hookStatus.values.contains(.installed)
                       ? L10n.t("Inicie o Claude Code ou o Codex e o mascote acompanha.", "Start Claude Code or Codex and the mascot follows along.")
                       : L10n.t("Conecte o Claude Code ou o Codex em Ajustes → Agentes.", "Connect Claude Code or Codex in Settings → Agents."))
        } else {
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(agents.sessions) { session in SessionRow(agents: agents, session: session) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func emptyState(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 20, weight: .light)).foregroundStyle(Palette.muted)
            Text(title).font(.system(size: 12, weight: .medium))
            Text(detail).font(.system(size: 10)).foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            Button(L10n.t("Abrir Ajustes", "Open Settings"), action: openSettings)
                .buttonStyle(.plain).font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.accent)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panelCard(cornerRadius: 14)
    }
}

/// O pedido que está na frente: permissão, pergunta ou decisão no app do agente.
struct DecisionCard: View {
    var agents: AgentMonitor

    var body: some View {
        if let permission = agents.permissions.first {
            if let questions = permission.questions {
                QuestionCard(agents: agents, permission: permission, questions: questions,
                             remaining: agents.permissions.count - 1)
                    .id(permission.id)
            } else {
                PermissionCard(agents: agents, permission: permission, remaining: agents.permissions.count - 1)
            }
        } else if let session = agents.prompts.first, let prompt = session.prompt {
            PromptCard(agents: agents, session: session, prompt: prompt, remaining: agents.prompts.count - 1)
        }
    }
}

private struct SessionRow: View {
    var agents: AgentMonitor
    let session: AgentSession

    private var tint: Color {
        switch session.activity {
        case .waiting: .orange
        case .error: Color(red: 1, green: 0.45, blue: 0.45)
        case .idle: Palette.muted
        default: Palette.accent
        }
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: session.agent == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 22, height: 22)
                .background(Color(white: 0.13), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityLabel(session.agent.displayName)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.displayName).font(.system(size: 11, weight: .medium)).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 4) {
                    Circle().fill(tint).frame(width: 5, height: 5)
                    Text(session.activity.label).lineLimit(1)
                    Text("·")
                    Text(session.activitySince, style: .relative).monospacedDigit().lineLimit(1)
                }
                .font(.system(size: 9))
                .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            Button { agents.focusTerminal(session) } label: {
                Image(systemName: "terminal").font(.system(size: 11)).foregroundStyle(Palette.muted)
                    .frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(session.processID == nil)
            .help(L10n.t("Ir para o terminal desta sessão", "Go to this session's terminal"))
            .accessibilityLabel(L10n.t("Ir para o terminal de \(session.displayName)", "Go to the terminal for \(session.displayName)"))
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .panelCard(cornerRadius: 10)
        .accessibilityElement(children: .combine)
    }
}

/// Card de permissão: permitir, negar ou deixar o agente perguntar no terminal.
struct PermissionCard: View {
    var agents: AgentMonitor
    let permission: PendingPermission
    let remaining: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "hand.raised.fill").foregroundStyle(.orange)
                Text("\(permission.agent.displayName) · \(permission.project)")
                    .font(.system(size: 11, weight: .medium)).lineLimit(1)
                Spacer(minLength: 4)
                if remaining > 0 {
                    Text("+\(remaining)").font(.system(size: 9, weight: .semibold)).foregroundStyle(.orange)
                        .help(L10n.t("Outros pedidos esperando", "Other requests waiting"))
                }
                Text(permission.summary.tool)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color(white: 0.16), in: Capsule())
            }
            if !permission.summary.detail.isEmpty {
                Text(permission.summary.detail)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color(white: 0.85))
                    .lineLimit(3)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(7)
                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 7))
            }
            HStack(spacing: 6) {
                Button { agents.decide(permission.id, allow: true) } label: {
                    Text(L10n.t("Permitir", "Allow")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(Palette.accent, in: RoundedRectangle(cornerRadius: 8))
                }
                .keyboardShortcut(.defaultAction)
                Button { agents.decide(permission.id, allow: false) } label: {
                    Text(L10n.t("Negar", "Deny")).font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(white: 0.3)))
                }
                Button { agents.decide(permission.id, allow: nil); agents.focusTerminal(for: permission) } label: {
                    Label(L10n.t("No terminal", "In terminal"), systemImage: "terminal").font(.system(size: 10))
                        .foregroundStyle(Palette.muted).frame(height: 26)
                }
                .help(L10n.t("Deixar o agente perguntar no próprio terminal", "Let the agent ask in its own terminal"))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color(red: 0.2, green: 0.13, blue: 0.05).opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.t("Pedido de permissão de \(permission.agent.displayName): \(permission.summary.tool)", "Permission request from \(permission.agent.displayName): \(permission.summary.tool)"))
    }
}

/// Perguntas de múltipla escolha do agente (AskUserQuestion), respondidas na notch.
struct QuestionCard: View {
    var agents: AgentMonitor
    let permission: PendingPermission
    let questions: [AgentQuestion]
    let remaining: Int
    @State private var selected: [String: Set<String>] = [:]
    @State private var other: [String: String] = [:]

    private func answer(for question: AgentQuestion) -> String {
        let chosen = question.options.map(\.label).filter { selected[question.question, default: []].contains($0) }
        let typed = other[question.question, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        if question.multiSelect { return (chosen + (typed.isEmpty ? [] : [typed])).joined(separator: ", ") }
        return typed.isEmpty ? chosen.first ?? "" : typed
    }

    private var isComplete: Bool { questions.allSatisfy { !answer(for: $0).isEmpty } }

    private func toggle(_ label: String, in question: AgentQuestion) {
        var set = selected[question.question, default: []]
        if question.multiSelect {
            if set.contains(label) { set.remove(label) } else { set.insert(label) }
        } else {
            set = set.contains(label) ? [] : [label]
            other[question.question] = ""
        }
        selected[question.question] = set
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "questionmark.bubble.fill").foregroundStyle(Palette.accent)
                Text("\(permission.agent.displayName) · \(permission.project)")
                    .font(.system(size: 11, weight: .medium)).lineLimit(1)
                Spacer(minLength: 4)
                if remaining > 0 {
                    Text("+\(remaining)").font(.system(size: 9, weight: .semibold)).foregroundStyle(.orange)
                        .help(L10n.t("Outros pedidos esperando", "Other requests waiting"))
                }
                Text(L10n.t("Pergunta", "Question")).font(.system(size: 9, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color(white: 0.16), in: Capsule())
            }
            ForEach(questions) { question in questionView(question) }
            HStack(spacing: 6) {
                Button { agents.answer(permission.id, answers: Dictionary(uniqueKeysWithValues: questions.map { ($0.question, answer(for: $0)) })) } label: {
                    Text(L10n.t("Responder", "Answer")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(Palette.accent.opacity(isComplete ? 1 : 0.35), in: RoundedRectangle(cornerRadius: 8))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!isComplete)
                Button { agents.decide(permission.id, allow: nil); agents.focusTerminal(for: permission) } label: {
                    Label(L10n.t("No terminal", "In terminal"), systemImage: "terminal").font(.system(size: 10))
                        .foregroundStyle(Palette.muted).frame(height: 26)
                }
                .help(L10n.t("Responder no próprio terminal do agente", "Answer in the agent's own terminal"))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color(red: 0.05, green: 0.18, blue: 0.15).opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.accent.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.t("Pergunta de \(permission.agent.displayName)", "Question from \(permission.agent.displayName)"))
    }

    private func questionView(_ question: AgentQuestion) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if !question.header.isEmpty {
                    Text(question.header.uppercased()).font(.system(size: 8, weight: .bold)).foregroundStyle(Palette.accent)
                }
                if question.multiSelect {
                    Text(L10n.t("várias opções", "multiple choice")).font(.system(size: 8)).foregroundStyle(Palette.muted)
                }
            }
            Text(question.question).font(.system(size: 11, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(question.options) { option in
                let isOn = selected[question.question, default: []].contains(option.label)
                Button { toggle(option.label, in: question) } label: {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: question.multiSelect
                              ? (isOn ? "checkmark.square.fill" : "square")
                              : (isOn ? "largecircle.fill.circle" : "circle"))
                            .font(.system(size: 11))
                            .foregroundStyle(isOn ? Palette.accent : Palette.muted)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(option.label).font(.system(size: 11, weight: isOn ? .semibold : .regular))
                            if !option.detail.isEmpty {
                                Text(option.detail).font(.system(size: 9)).foregroundStyle(Palette.muted).lineLimit(2)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(isOn ? Palette.accent.opacity(0.12) : Color.black.opacity(0.25),
                                in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
            TextField(L10n.t("Outra resposta…", "Other answer…"), text: Binding(
                get: { other[question.question, default: ""] },
                set: { text in
                    other[question.question] = text
                    if !question.multiSelect, !text.isEmpty { selected[question.question] = [] }
                }))
                .textFieldStyle(.plain)
                .font(.system(size: 10))
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 7))
        }
    }
}

/// O agente terminou o turno com uma pergunta que só pode ser respondida no app dele.
struct PromptCard: View {
    var agents: AgentMonitor
    let session: AgentSession
    let prompt: AgentPromptInfo
    let remaining: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(session.agent == .claude ? "CLAUDE" : "CODEX")
                    .font(.system(size: 8, weight: .bold)).foregroundStyle(.black)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Color.orange, in: Capsule())
                Text(session.displayName).font(.system(size: 11, weight: .medium)).lineLimit(1)
                Spacer(minLength: 4)
                if remaining > 0 {
                    Text("+\(remaining)").font(.system(size: 9, weight: .semibold)).foregroundStyle(.orange)
                        .help(L10n.t("Outras sessões esperando você", "Other sessions waiting for you"))
                }
                Text(prompt.kind == .nextStep ? L10n.t("Precisa de você", "Needs you") : L10n.t("Precisa da sua resposta", "Needs your answer"))
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(.orange)
            }
            Text(prompt.message)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if !prompt.options.isEmpty {
                (Text(session.agent == .claude ? L10n.t("Opções no Claude: ", "Options in Claude: ") : L10n.t("Opções no agente: ", "Options in the agent: ")).foregroundStyle(Palette.muted)
                 + Text(prompt.options.joined(separator: " · ")))
                    .font(.system(size: 10))
                    .lineLimit(2)
            }
            HStack(spacing: 6) {
                Button { agents.openAgent(session) } label: {
                    Label(session.agent == .claude ? L10n.t("Ir para o Claude", "Go to Claude") : L10n.t("Ir para o agente", "Go to the agent"), systemImage: "arrow.up.forward.app")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(Palette.accent, in: RoundedRectangle(cornerRadius: 8))
                }
                .keyboardShortcut(.defaultAction)
                Button { agents.dismissPrompt(session) } label: {
                    Text(L10n.t("Dispensar", "Dismiss")).font(.system(size: 10)).foregroundStyle(Palette.muted)
                        .padding(.horizontal, 10).frame(height: 26)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(white: 0.3)))
                }
                .help(L10n.t("Esconder este aviso; a pergunta continua no app do agente", "Hide this notice; the question stays in the agent's app"))
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color(red: 0.2, green: 0.13, blue: 0.05).opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.t("\(session.agent.displayName) precisa de você: \(prompt.message)", "\(session.agent.displayName) needs you: \(prompt.message)"))
    }
}
