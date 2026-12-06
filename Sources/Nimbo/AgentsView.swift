import SwiftUI
import NimboCore

/// Aba Agentes: o mascote, pedidos de permissão e as sessões do Claude Code e do Codex.
struct AgentsView: View {
    var agents: AgentMonitor
    var compact: Bool
    var openSettings: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            if let permission = agents.permissions.first {
                PermissionCard(agents: agents, permission: permission, remaining: agents.permissions.count - 1)
            }
            HStack(spacing: 8) {
                mascotCard
                sessionList
            }
        }
    }

    private var mascotCard: some View {
        VStack(spacing: 6) {
            IsolatedMascot(mood: agents.mood, size: compact ? 78 : 92,
                       animated: !reduceMotion, poked: agents.isPoked,
                       tracksPointer: agents.preferences.eyeTracking)
                .contentShape(Rectangle())
                .onTapGesture { agents.poke() }
                .help("Clique para cutucar")
            Text(agents.statusLine)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(agents.permissions.isEmpty ? Palette.muted : .orange)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
            Button {
                agents.setDoNotDisturb(!agents.preferences.doNotDisturb)
            } label: {
                Label(agents.preferences.doNotDisturb ? "Não perturbe" : "Avisos ligados",
                      systemImage: agents.preferences.doNotDisturb ? "moon.fill" : "bell")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(agents.preferences.doNotDisturb ? Palette.mint : Palette.muted)
            }
            .buttonStyle(.plain)
            .help("Não perturbe: sem sons, sem abrir a notch e permissões ficam no terminal")
        }
        .padding(10)
        .frame(width: compact ? 128 : 150)
        .frame(maxHeight: .infinity)
        .panelCard(cornerRadius: 14)
    }

    @ViewBuilder private var sessionList: some View {
        if !agents.preferences.isEnabled {
            emptyState(icon: "powersleep", title: "Agentes desligados",
                       detail: "Ligue em Ajustes → Agentes para acompanhar o Claude Code e o Codex.")
        } else if case .failed(let message) = agents.serverState {
            emptyState(icon: "exclamationmark.triangle", title: "Servidor local parado", detail: message)
        } else if agents.sessions.isEmpty {
            emptyState(icon: "sparkles", title: "Nenhuma sessão agora",
                       detail: agents.hookStatus.values.contains(.installed)
                       ? "Inicie o Claude Code ou o Codex e o mascote acompanha."
                       : "Conecte o Claude Code ou o Codex em Ajustes → Agentes.")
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
            Button("Abrir Ajustes", action: openSettings)
                .buttonStyle(.plain).font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.mint)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panelCard(cornerRadius: 14)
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
        default: Palette.mint
        }
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: session.agent == .claude ? "sparkle" : "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Palette.mint)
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
            .help("Ir para o terminal desta sessão")
            .accessibilityLabel("Ir para o terminal de \(session.displayName)")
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
                        .help("Outros pedidos esperando")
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
                    Text("Permitir").font(.system(size: 11, weight: .semibold)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(Palette.mint, in: RoundedRectangle(cornerRadius: 8))
                }
                .keyboardShortcut(.defaultAction)
                Button { agents.decide(permission.id, allow: false) } label: {
                    Text("Negar").font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(white: 0.3)))
                }
                Button { agents.decide(permission.id, allow: nil); agents.focusTerminal(for: permission) } label: {
                    Label("No terminal", systemImage: "terminal").font(.system(size: 10))
                        .foregroundStyle(Palette.muted).frame(height: 26)
                }
                .help("Deixar o agente perguntar no próprio terminal")
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color(red: 0.2, green: 0.13, blue: 0.05).opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange.opacity(0.45), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pedido de permissão de \(permission.agent.displayName): \(permission.summary.tool)")
    }
}
