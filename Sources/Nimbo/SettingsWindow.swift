import AppKit
import SwiftUI
import NimboCore
import NimboMixer

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "Geral", appearance = "Aparência", agents = "Agentes", focus = "Foco"
    case music = "Música", volume = "Volume", weather = "Clima", about = "Sobre"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .agents: "sparkles"
        case .focus: "circle.dotted"
        case .music: "music.note"
        case .volume: "slider.vertical.3"
        case .weather: "cloud.sun"
        case .about: "info.circle"
        }
    }
}

/// Janela de Ajustes com todas as opções do Nimbo.
@MainActor
final class SettingsWindowController {
    private let model: AppModel
    private let selection = SettingsSelection()
    private var window: NSWindow?

    init(model: AppModel) { self.model = model }

    func show(_ section: SettingsSection) {
        selection.section = section
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 520),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Ajustes do Nimbo"
            window.identifier = NSUserInterfaceItemIdentifier("NimboSettings")
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 640, height: 440)
            window.contentView = NSHostingView(rootView: SettingsView(model: model, selection: selection))
            window.center()
            window.setFrameAutosaveName("NimboSettings")
            self.window = window
        }
        model.agents.refreshHookStatus()
        model.preferences.refreshLaunchAtLogin()
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor @Observable
final class SettingsSelection {
    var section: SettingsSection = .general
}

struct SettingsView: View {
    var model: AppModel
    @Bindable var selection: SettingsSelection

    var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: Binding(get: { Optional(selection.section) },
                                                              set: { if let s = $0 { selection.section = s } })) { section in
                Label(section.rawValue, systemImage: section.symbol).tag(section)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 180, max: 220)
        } detail: {
            detail
                .navigationTitle(selection.section.rawValue)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .tint(Palette.mint)
    }

    @ViewBuilder private var detail: some View {
        switch selection.section {
        case .general: GeneralSettings(model: model, preferences: model.preferences)
        case .appearance: AppearanceSettingsView(settings: model.appearance)
        case .agents: AgentSettingsView(agents: model.agents, preferences: model.agents.preferences)
        case .focus: FocusSettingsView(timer: model.focus, power: model.power, preferences: model.preferences)
        case .music: MusicSettingsView(music: model.music)
        case .volume: MixerSettingsView(model: model.mixer)
        case .weather: WeatherSettingsView(weather: model.weather)
        case .about: AboutView()
        }
    }
}

// MARK: - Geral

private struct GeneralSettings: View {
    var model: AppModel
    @Bindable var preferences: NimboPreferences

    var body: some View {
        Form {
            Section("Abertura") {
                Toggle("Abrir ao iniciar sessão no Mac", isOn: Binding(get: { preferences.launchAtLogin },
                                                                       set: { preferences.setLaunchAtLogin($0) }))
                if preferences.launchAtLoginStatus == .requiresApproval {
                    HStack {
                        Text("O macOS precisa da sua aprovação em Itens de Início.").font(.caption).foregroundStyle(.secondary)
                        Button("Abrir Ajustes do Sistema") { preferences.openLoginItemsSettings() }
                    }
                }
                if let error = preferences.launchAtLoginError {
                    Text(error).font(.caption).foregroundStyle(.orange)
                }
            }
            Section("Notch") {
                Toggle("Abrir ao passar o mouse", isOn: $preferences.hoverToExpand)
                Text("Desligado, a notch abre com um clique. Em tela cheia o mouse continua abrindo.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Recolher depois de", selection: $preferences.collapseDelay) {
                    ForEach(NimboPreferences.collapseChoices, id: \.self) { delay in
                        Text(delay < 1 ? "\(Int(delay * 1000)) ms" : String(format: "%.1f s", delay)).tag(delay)
                    }
                }
                Toggle("Mostrar a frase no rodapé", isOn: $preferences.showTagline)
            }
            Section("Abas") {
                ForEach(NotchTab.allCases, id: \.self) { tab in
                    Toggle(isOn: Binding(
                        get: { !preferences.hiddenTabs.contains(tab.rawValue) },
                        set: { visible in
                            if visible { preferences.hiddenTabs.remove(tab.rawValue) }
                            else if model.visibleTabs.count > 1 { preferences.hiddenTabs.insert(tab.rawValue) }
                            model.ensureVisibleTab()
                        })) {
                        Label(tab.rawValue, systemImage: tab.symbol)
                    }
                    .disabled(model.visibleTabs == [tab])
                }
                Picker("Aba ao abrir o Nimbo", selection: $preferences.startTab) {
                    Text("Primeira visível").tag("")
                    ForEach(model.visibleTabs, id: \.self) { tab in Text(tab.rawValue).tag(tab.rawValue) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Aparência

private struct AppearanceSettingsView: View {
    @Bindable var settings: AppearanceSettings
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Form {
            Section("Tamanho do painel aberto") {
                slider("Largura", value: $settings.expandedWidth, range: NotchGeometry.widthRange) { "\(Int($0.rounded())) pt" }
                slider("Altura", value: $settings.expandedHeight, range: NotchGeometry.heightRange) { "\(Int($0.rounded())) pt" }
                Button("Tamanho padrão (480 × 320)") { settings.restoreDimensions() }
            }
            Section("Opacidade do fundo") {
                slider("Painel aberto", value: $settings.expandedOpacity, range: 0...1) { "\(Int(($0 * 100).rounded()))%" }
                slider("Notch retraída", value: $settings.collapsedOpacity, range: 0...1) { "\(Int(($0 * 100).rounded()))%" }
                Text(reduceTransparency
                     ? "O macOS está com Reduzir Transparência ativo. Suas preferências valem ao desativá-lo."
                     : "Texto e controles continuam opacos; só o fundo muda.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Button("Restaurar aparência padrão") { settings.restore() }
            }
        }
        .formStyle(.grouped)
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                        format: @escaping (Double) -> String) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range).frame(width: 220)
                Text(format(value.wrappedValue)).monospacedDigit().foregroundStyle(.secondary).frame(width: 52, alignment: .trailing)
            }
        }
    }
}

// MARK: - Agentes

private struct AgentSettingsView: View {
    var agents: AgentMonitor
    @Bindable var preferences: AgentPreferences

    var body: some View {
        Form {
            Section {
                Toggle("Acompanhar agentes de código", isOn: Binding(get: { preferences.isEnabled },
                                                                     set: { agents.setEnabled($0) }))
                LabeledContent("Servidor local") {
                    switch agents.serverState {
                    case .ready: Text("Ativo em 127.0.0.1:\(String(AgentHookConfig.port))").foregroundStyle(.secondary)
                    case .starting: Text("Iniciando…").foregroundStyle(.secondary)
                    case .stopped: Text("Desligado").foregroundStyle(.secondary)
                    case .failed(let message): Text(message).foregroundStyle(.orange)
                    }
                }
            } footer: {
                Text("O Nimbo recebe os eventos pelos hooks oficiais e só escuta neste Mac. Nada sai do computador.")
            }
            Section("Conexões") {
                ForEach(AgentKind.allCases, id: \.self) { agent in connectionRow(agent) }
                if let message = agents.setupMessage {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
                Text("Conectar adiciona hooks do Nimbo às configurações do agente, sem mexer nos de outros apps. "
                     + "Uma cópia do arquivo fica salva com a extensão .nimbo-backup. Sessões já abertas aparecem a partir da próxima ação.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Permissões") {
                Toggle("Pedir permissões na notch", isOn: $preferences.permissionCards)
                Text("Permitir ou negar ferramentas do Claude Code e do Codex sem ir ao terminal. Desligado, o agente pergunta no próprio terminal. "
                     + "Se o Clawd on Desk também estiver aberto, desligue as bolhas de permissão dele para não receber o pedido duas vezes.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Abrir a notch quando um agente pedir atenção", isOn: $preferences.expandOnAttention)
            }
            Section("Avisos") {
                Toggle("Som ao concluir uma tarefa", isOn: $preferences.soundOnDone)
                Toggle("Som ao pedir permissão", isOn: $preferences.soundOnAttention)
                Toggle("Não perturbe", isOn: Binding(get: { preferences.doNotDisturb }, set: { agents.setDoNotDisturb($0) }))
                Text("Não perturbe silencia os sons, não abre a notch e deixa as permissões no terminal.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Mascote") {
                HStack(spacing: 16) {
                    ForEach([MascotMood.thinking, .typing, .juggling(2), .attention, .happy, .sleeping], id: \.self) { mood in
                        VStack(spacing: 2) {
                            MascotView(mood: mood, size: 44, animated: true)
                            Text(label(mood)).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 10))
                Toggle("Mostrar o mascote na notch, mesmo recolhida", isOn: $preferences.mascotInNotch)
                Toggle("Animar o mascote na notch", isOn: $preferences.animateInNotch)
                    .disabled(!preferences.mascotInNotch)
                Toggle("Olhos seguem o cursor", isOn: $preferences.eyeTracking)
                Picker("Cochilar depois de", selection: Binding(get: { preferences.sleepAfter }, set: { agents.setSleepAfter($0) })) {
                    ForEach(AgentPreferences.sleepChoices, id: \.self) { seconds in
                        Text(seconds < 60 ? "\(Int(seconds)) s" : "\(Int(seconds / 60)) min").tag(seconds)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { agents.refreshHookStatus() }
    }

    private func label(_ mood: MascotMood) -> String {
        switch mood {
        case .thinking: "Pensando"
        case .typing: "Trabalhando"
        case .juggling: "Subagentes"
        case .attention: "Atenção"
        case .happy: "Concluído"
        case .sleeping: "Dormindo"
        default: ""
        }
    }

    @ViewBuilder private func connectionRow(_ agent: AgentKind) -> some View {
        let status = agents.hookStatus[agent] ?? .notInstalled
        LabeledContent {
            HStack {
                switch status {
                case .installed:
                    Label("Conectado", systemImage: "checkmark.circle.fill").foregroundStyle(Palette.mint)
                    Button("Desconectar") { agents.disconnect(agent) }
                case .partial:
                    Label("Incompleto", systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                    Button("Reparar") { agents.connect(agent) }
                case .notInstalled:
                    Button("Conectar") { agents.connect(agent) }
                        .disabled(!AgentHookSetup.isAgentPresent(agent))
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(agent.displayName)
                Text(detail(agent)).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func detail(_ agent: AgentKind) -> String {
        guard AgentHookSetup.isAgentPresent(agent) else { return "Não encontrado neste Mac" }
        if agent == .codex, !AgentHookSetup.codexHooksEnabled { return "~/.codex/hooks.json · hooks desligados no config.toml" }
        return agent == .claude ? "~/.claude/settings.json" : "~/.codex/hooks.json"
    }
}



// MARK: - Foco

private struct FocusSettingsView: View {
    var timer: FocusTimer
    var power: PowerMonitor
    @Bindable var preferences: NimboPreferences

    var body: some View {
        Form {
            Section("Sessão de foco") {
                Picker("Duração", selection: Binding(get: { Int(timer.session.duration / 60) },
                                                     set: { timer.reset(minutes: $0) })) {
                    ForEach([15, 25, 50], id: \.self) { Text("\($0) minutos").tag($0) }
                    if ![15, 25, 50].contains(Int(timer.session.duration / 60)) {
                        Text("\(Int(timer.session.duration / 60)) minutos").tag(Int(timer.session.duration / 60))
                    }
                }
                .disabled(timer.isRunning)
                Toggle("Som ao concluir", isOn: $preferences.focusSound)
                LabeledContent("Sessões concluídas hoje", value: "\(timer.completedToday)")
            }
            Section("Energia") {
                Toggle("Manter o Mac acordado", isOn: Binding(get: { power.keepingAwake }, set: { _ in power.toggleAwake() }))
                Text("Evita o repouso automático enquanto o Nimbo estiver aberto. Fechar a tampa ou escolher Repousar continua funcionando.")
                    .font(.caption).foregroundStyle(.secondary)
                if let error = power.error { Text(error).font(.caption).foregroundStyle(.orange) }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Música

private struct MusicSettingsView: View {
    var music: MusicService

    var body: some View {
        Form {
            Section("Player") {
                Picker("Player principal", selection: Binding(get: { music.player }, set: { music.select($0) })) {
                    ForEach(MusicPlayer.allCases) { Text($0.name).tag($0) }
                }
                LabeledContent("Estado") {
                    if !music.isRunning { Text("\(music.player.name) fechado").foregroundStyle(.secondary) }
                    else if music.isAuthorized { Text("Conectado").foregroundStyle(.secondary) }
                    else { Button("Conectar") { Task { await music.connect() } }.disabled(music.isBusy) }
                }
                if let message = music.message { Text(message).font(.caption).foregroundStyle(.orange) }
            }
            Section {
                Text("O Nimbo usa a permissão de Automação do macOS para ler a faixa e enviar play/pause. "
                     + "Ele nunca abre o player nem inicia a reprodução sozinho.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Clima

private struct WeatherSettingsView: View {
    var weather: WeatherService

    var body: some View {
        Form {
            Section("Local") {
                LabeledContent("Cidade", value: "\(WeatherService.city), \(WeatherService.region)")
                LabeledContent("Atualização", value: "A cada 20 minutos")
                if let updated = weather.updatedAt {
                    LabeledContent("Última atualização") { Text(updated, style: .relative) }
                }
                Button(weather.isLoading ? "Atualizando…" : "Atualizar agora") { Task { await weather.refresh(force: true) } }
                    .disabled(weather.isLoading)
                if let error = weather.error { Text(error).font(.caption).foregroundStyle(.orange) }
            }
            Section {
                Text("Dados do Open-Meteo (CC BY 4.0), com coordenadas fixas. O Nimbo não pede a sua localização.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Sobre

private struct AboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "dev") (\(info?["CFBundleVersion"] as? String ?? "0"))"
    }

    var body: some View {
        VStack(spacing: 12) {
            MascotView(mood: .happy, size: 96, animated: true)
                .padding(16)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 24))
            Text("Nimbo").font(.system(size: 22, weight: .semibold, design: .rounded))
            Text("Versão \(version)").foregroundStyle(.secondary)
            Text("Uma notch mais tranquila para o Mac. Local, sem conta e sem telemetria.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text("Volume por app baseado no projeto volume_mixer. Acompanhamento de agentes inspirado no Clawd on Desk, com mascote e código próprios.")
                .font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }
}
