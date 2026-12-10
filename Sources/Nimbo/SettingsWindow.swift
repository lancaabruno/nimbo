import AppKit
import SwiftUI
import NimboCore
import NimboMixer

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "Geral", appearance = "Aparência", indicators = "Indicadores", overview = "Resumo", agents = "Agentes"
    case focus = "Foco", calendar = "Calendário", music = "Música", volume = "Volume", weather = "Clima"
    case updates = "Atualizações", about = "Sobre"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .indicators: "dot.radiowaves.left.and.right"
        case .overview: "square.grid.2x2"
        case .agents: "sparkles"
        case .focus: "circle.dotted"
        case .calendar: "calendar"
        case .music: "music.note"
        case .volume: "slider.vertical.3"
        case .weather: "cloud.sun"
        case .updates: "arrow.down.circle"
        case .about: "info.circle"
        }
    }
    var title: String {
        switch self {
        case .general: L10n.t("Geral", "General")
        case .appearance: L10n.t("Aparência", "Appearance")
        case .indicators: L10n.t("Indicadores", "Indicators")
        case .overview: L10n.t("Resumo", "Overview")
        case .agents: L10n.t("Agentes", "Agents")
        case .focus: L10n.t("Foco", "Focus")
        case .calendar: L10n.t("Calendário", "Calendar")
        case .music: L10n.t("Música", "Music")
        case .volume: "Volume"
        case .weather: L10n.t("Clima", "Weather")
        case .updates: L10n.t("Atualizações", "Updates")
        case .about: L10n.t("Sobre", "About")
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
            window.title = L10n.t("Ajustes do Nimbo", "Nimbo Settings")
            window.identifier = NSUserInterfaceItemIdentifier("NimboSettings")
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 640, height: 440)
            window.contentView = NSHostingView(rootView: SettingsView(model: model, selection: selection))
            window.center()
            window.setFrameAutosaveName("NimboSettings")
            self.window = window
        }
        window?.title = L10n.t("Ajustes do Nimbo", "Nimbo Settings")
        model.agents.refreshHookStatus()
        model.preferences.refreshLaunchAtLogin()
        model.preferences.refreshDisplays()
        model.indicators.refreshPermissions()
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
                Label(section.title, systemImage: section.symbol).tag(section)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 180, max: 220)
        } detail: {
            detail
                .navigationTitle(selection.section.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .tint(Palette.accent)
        // Sem barras de rolagem também aqui: seções longas rolam pelo trackpad, sem barra.
        .scrollIndicators(.never)
        .environment(\.locale, model.preferences.language.locale)
        .id(model.preferences.language)
    }

    @ViewBuilder private var detail: some View {
        switch selection.section {
        case .general: GeneralSettings(model: model, preferences: model.preferences)
        case .appearance: AppearanceSettingsView(settings: model.appearance)
        case .indicators: IndicatorSettingsView(indicators: model.indicators)
        case .overview: OverviewSettingsView(model: model, preferences: model.preferences)
        case .agents: AgentSettingsView(agents: model.agents, preferences: model.agents.preferences)
        case .focus: FocusSettingsView(timer: model.focus, power: model.power, preferences: model.preferences)
        case .calendar: CalendarSettingsView(calendar: model.calendar)
        case .music: MusicSettingsView(music: model.music)
        case .volume: MixerSettingsView(model: model.mixer)
        case .weather: WeatherSettingsView(weather: model.weather)
        case .updates: UpdateSettingsView(updater: model.updater)
        case .about: AboutView(openWelcome: { model.openWelcome?() })
        }
    }
}

// MARK: - Geral

private struct GeneralSettings: View {
    var model: AppModel
    @Bindable var preferences: NimboPreferences

    var body: some View {
        Form {
            Section(L10n.t("Idioma", "Language")) {
                Picker(L10n.t("Idioma do Nimbo", "Nimbo language"), selection: $preferences.languageChoice) {
                    Text(L10n.t("Igual ao macOS (\(AppLanguage.preferred().nativeName))",
                                "Same as macOS (\(AppLanguage.preferred().nativeName))")).tag(AppLanguage?.none)
                    ForEach(AppLanguage.allCases) { Text($0.nativeName).tag(Optional($0)) }
                }
            }
            Section(L10n.t("Abertura", "Startup")) {
                Toggle(L10n.t("Abrir ao iniciar sessão no Mac", "Open at login"), isOn: Binding(get: { preferences.launchAtLogin },
                                                                       set: { preferences.setLaunchAtLogin($0) }))
                if preferences.launchAtLoginStatus == .requiresApproval {
                    HStack {
                        Text(L10n.t("O macOS precisa da sua aprovação em Itens de Início.", "macOS needs your approval in Login Items.")).font(.caption).foregroundStyle(.secondary)
                        Button(L10n.t("Abrir Ajustes do Sistema", "Open System Settings")) { preferences.openLoginItemsSettings() }
                    }
                }
                if let error = preferences.launchAtLoginError {
                    Text(error).font(.caption).foregroundStyle(.orange)
                }
            }
            Section(L10n.t("Tela", "Display")) {
                Picker(L10n.t("Mostrar o Nimbo em", "Show Nimbo on"), selection: $preferences.display) {
                    Text(L10n.t("Automático (tela com notch)", "Automatic (screen with notch)")).tag(NimboDisplay.automatic)
                    Text(L10n.t("Tela principal (barra de menus)", "Main display (menu bar)")).tag(NimboDisplay.primary)
                    Text(L10n.t("Todas as telas (segue o mouse)", "All displays (follows the mouse)")).tag(NimboDisplay.followPointer)
                    Divider()
                    ForEach(preferences.connectedDisplays) { display in
                        Text(display.hasNotch ? L10n.t("\(display.name) (com notch)", "\(display.name) (with notch)") : display.name)
                            .tag(display.id)
                    }
                    if ![NimboDisplay.automatic, NimboDisplay.primary, NimboDisplay.followPointer].contains(preferences.display),
                       !preferences.connectedDisplays.contains(where: { $0.id == preferences.display }) {
                        Text(L10n.t("Tela desconectada", "Disconnected display")).tag(preferences.display)
                    }
                }
                Text(preferences.display == NimboDisplay.followPointer
                     ? L10n.t("O Nimbo vai para a tela onde está o mouse quando a notch está recolhida.",
                              "Nimbo moves to the display with the mouse pointer while the notch is collapsed.")
                     : L10n.t("Se a tela escolhida for desconectada, o Nimbo volta para o automático e retorna quando ela for reconectada.",
                              "If the chosen display is disconnected, Nimbo falls back to automatic and returns when it's reconnected."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Notch") {
                Toggle(L10n.t("Abrir ao passar o mouse", "Open on hover"), isOn: $preferences.hoverToExpand)
                Text(L10n.t("Desligado, a notch abre com um clique. Em tela cheia o mouse continua abrindo.", "When off, the notch opens with a click. In full screen, hovering still opens it."))
                    .font(.caption).foregroundStyle(.secondary)
                Picker(L10n.t("Recolher depois de", "Collapse after"), selection: $preferences.collapseDelay) {
                    ForEach(NimboPreferences.collapseChoices, id: \.self) { delay in
                        Text(delay < 1 ? "\(Int(delay * 1000)) ms" : String(format: "%.1f s", delay)).tag(delay)
                    }
                }
                Toggle(L10n.t("Mostrar a frase no rodapé", "Show the footer tagline"), isOn: $preferences.showTagline)
            }
            Section(L10n.t("Notch recolhida", "Collapsed notch")) {
                Picker(L10n.t("Mostrar à direita da câmera", "Show right of the camera"), selection: $preferences.collapsedDisplay) {
                    ForEach(CollapsedItem.allCases) { Text($0.title).tag(CollapsedDisplay.item($0)) }
                    Divider()
                    Text(L10n.t("Nada", "Nothing")).tag(CollapsedDisplay.nothing)
                    Text(L10n.t("Revezar entre itens", "Cycle through items")).tag(CollapsedDisplay.cycle)
                }
                if preferences.collapsedDisplay == .cycle {
                    ForEach(CollapsedItem.allCases) { item in
                        Toggle(item.title, isOn: Binding(
                            get: { preferences.collapsedCycleItems.contains(item) },
                            set: { on in
                                if on { preferences.collapsedCycleItems.insert(item) }
                                else { preferences.collapsedCycleItems.remove(item) }
                            }))
                    }
                    Picker(L10n.t("Trocar a cada", "Switch every"), selection: $preferences.collapsedCycleInterval) {
                        ForEach(NimboPreferences.cycleIntervalChoices, id: \.self) { Text("\(Int($0)) s").tag($0) }
                    }
                }
                Text(L10n.t("Volume, música, timer em andamento e outros avisos ao vivo passam na frente. Clima e Foco do macOS só aparecem quando há o que mostrar.",
                            "Volume, music, a running timer and other live alerts take this spot while they're on. Weather and macOS Focus only show when there's something to show."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                TabArrangementEditor(model: model)
                Picker(L10n.t("Aba ao abrir o Nimbo", "Tab when Nimbo opens"), selection: $preferences.startTab) {
                    Text(L10n.t("Primeira visível", "First visible")).tag("")
                    ForEach(model.visibleTabs, id: \.self) { tab in Text(tab.title).tag(tab.rawValue) }
                }
                Button(L10n.t("Ordem padrão", "Default order")) { model.restoreTabs() }
            } header: {
                Text(L10n.t("Abas", "Tabs"))
            } footer: {
                Text(L10n.t("Use as setas para reorganizar e a chave para mostrar ou esconder cada aba.",
                            "Use the arrows to reorder and the switch to show or hide each tab."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Indicadores

private struct IndicatorSettingsView: View {
    @Bindable var indicators: SystemIndicators

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $indicators.showVolume) {
                    Label(L10n.t("Volume", "Volume"), systemImage: "speaker.wave.2.fill")
                }
                Toggle(isOn: $indicators.showBrightness) {
                    Label(L10n.t("Brilho da tela", "Display brightness"), systemImage: "sun.max.fill")
                }
                Toggle(isOn: $indicators.showBluetooth) {
                    Label(L10n.t("Bluetooth conectado e desconectado", "Bluetooth connected and disconnected"),
                          systemImage: "headphones")
                }
                Toggle(isOn: $indicators.showFocusMode) {
                    Label(L10n.t("Foco do macOS", "macOS Focus"), systemImage: "moon.fill")
                }
                Toggle(isOn: $indicators.showMirroring) {
                    Label(L10n.t("Espelhamento de tela", "Screen Mirroring"), systemImage: "rectangle.on.rectangle")
                }
                Toggle(isOn: $indicators.showAirDrop) {
                    Label(L10n.t("Pedidos de AirDrop", "AirDrop requests"), systemImage: "airplayaudio")
                }
            } header: {
                Text(L10n.t("Mostrar na notch", "Show in the notch"))
            } footer: {
                Text(L10n.t("O que o Nimbo mostra sai da barra de menus do sistema (Som, Tela, Foco e Espelhamento de Tela ficam em \"Não mostrar\"). Desligue aqui para devolver como estava.",
                            "What Nimbo shows leaves the system menu bar (Sound, Display, Focus and Screen Mirroring are set to \"Don't Show\"). Turn it off here to put it back as it was."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("Permissões", "Permissions")) {
                if indicators.needsAccessibility {
                    permissionRow(
                        title: L10n.t("Acessibilidade", "Accessibility"),
                        detail: L10n.t("Para as teclas de volume e brilho aparecerem só no Nimbo e para responder ao AirDrop pela notch.",
                                       "So volume and brightness keys show only in Nimbo, and to answer AirDrop from the notch.")
                            + (indicators.accessibilityGranted ? "" : " " + L10n.t(
                                "Se o Nimbo já estiver ligado na lista, remova (−) e adicione de novo: o macOS não reconhece a versão atualizada.",
                                "If Nimbo is already on in the list, remove it (−) and add it again: macOS doesn't recognize the updated version.")),
                        granted: indicators.accessibilityGranted,
                        action: L10n.t("Permitir", "Allow")) { indicators.requestAccessibility() }
                }
                if indicators.showFocusMode {
                    permissionRow(
                        title: L10n.t("Acesso Total ao Disco", "Full Disk Access"),
                        detail: L10n.t("O macOS guarda o foco ativo numa pasta protegida. Adicione o Nimbo na lista e ative.",
                                       "macOS keeps the active Focus in a protected folder. Add Nimbo to the list and turn it on."),
                        granted: indicators.focusAccessGranted,
                        action: L10n.t("Abrir Ajustes", "Open Settings")) { indicators.openFullDiskAccessSettings() }
                }
                Text(L10n.t("Depois de uma atualização do Nimbo, o macOS pode pedir estas permissões de novo.",
                            "After a Nimbo update, macOS may ask for these permissions again."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { indicators.refreshPermissions() }
    }

    private func permissionRow(title: String, detail: String, granted: Bool, action: String,
                               perform: @escaping () -> Void) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Label(L10n.t("Permitido", "Allowed"), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green).labelStyle(.titleAndIcon)
            } else {
                Button(action, action: perform)
            }
        }
    }
}

// MARK: - Aparência

private struct AppearanceSettingsView: View {
    @Bindable var settings: AppearanceSettings
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var theme: ThemeStore { .shared }

    var body: some View {
        Form {
            Section(L10n.t("Formato", "Shape")) {
                Picker(L10n.t("Estilo", "Style"), selection: $settings.notchStyle) {
                    Text("Notch").tag(NotchStyle.notch)
                    Text("Dynamic Island").tag(NotchStyle.island)
                }
                .pickerStyle(.segmented)
                if settings.notchStyle == .island {
                    slider(L10n.t("Largura da ilha", "Island width"), value: $settings.islandWidth,
                           range: NotchGeometry.islandWidthRange) { "\(Int($0.rounded())) pt" }
                    slider(L10n.t("Altura da ilha", "Island height"), value: $settings.islandHeight,
                           range: NotchGeometry.islandHeightRange) { "\(Int($0.rounded())) pt" }
                    Button(L10n.t("Tamanho padrão da ilha (160 × 28)", "Default island size (160 × 28)")) { settings.restoreIslandSize() }
                    slider(L10n.t("Posição horizontal", "Horizontal position"), value: $settings.islandHorizontal, range: 0...1) {
                        abs($0 - 0.5) < 0.005 ? L10n.t("Centro", "Center")
                            : $0 < 0.5 ? L10n.t("\(Int(((0.5 - $0) * 200).rounded()))% à esq.", "\(Int(((0.5 - $0) * 200).rounded()))% left")
                            : L10n.t("\(Int((($0 - 0.5) * 200).rounded()))% à dir.", "\(Int((($0 - 0.5) * 200).rounded()))% right")
                    }
                    // Do topo (3 pt abaixo da borda) até a ilha encostar embaixo, na tela do Nimbo.
                    let highest = NotchPlacement.minTopOffset
                    let lowest = max(highest + 1,
                                     Double(NimboDisplay.target?.frame.height ?? 1080) - settings.islandHeight)
                    slider(L10n.t("Posição vertical", "Vertical position"), value: $settings.islandTopOffset, range: highest...lowest) {
                        $0 < highest + 0.5 ? L10n.t("Topo", "Top")
                            : $0 > lowest - 0.5 ? L10n.t("Base", "Bottom")
                            : L10n.t("\(Int($0.rounded())) pt do topo", "\(Int($0.rounded())) pt from top")
                    }
                    Button(L10n.t("Posição padrão (centro do topo)", "Default position (top center)")) { settings.restoreIslandPosition() }
                }
                Text(settings.notchStyle == .island
                     ? L10n.t("Uma ilha em cápsula flutua logo abaixo do topo e se abre com uma mola mais viva, como no iPhone. O tamanho vale para a ilha recolhida; ela cresce quando há música, foco ou avisos, e nunca fica menor que a câmera.",
                              "A capsule-shaped island floats just below the top and opens with a livelier spring, like on iPhone. The size applies to the collapsed island; it grows for music, focus or alerts, and never gets smaller than the camera.")
                     : L10n.t("A silhueta preta se une à câmera, com ombros no topo da tela.",
                              "The black silhouette joins the camera, with shoulders at the top of the screen."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("Tema", "Theme")) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("Cor de destaque", "Accent color"))
                    AccentSpectrumPicker()
                }
                .padding(.vertical, 4)
                Text(L10n.t("Muda só a cor: destaques, botões e o mascote. Avisos continuam em laranja.",
                            "Changes only the color: highlights, buttons and the mascot. Warnings stay orange."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("Mascote", "Mascot")) {
                MascotPicker().padding(.vertical, 4)
            }
            Section(L10n.t("Tamanho do painel aberto", "Open panel size")) {
                slider(L10n.t("Largura", "Width"), value: $settings.expandedWidth, range: NotchGeometry.widthRange) { "\(Int($0.rounded())) pt" }
                slider(L10n.t("Altura", "Height"), value: $settings.expandedHeight, range: NotchGeometry.heightRange) { "\(Int($0.rounded())) pt" }
                Button(L10n.t("Tamanho padrão (480 × 320)", "Default size (480 × 320)")) { settings.restoreDimensions() }
                Text(L10n.t("Dica: arraste um dos cantos de baixo do painel aberto para mudar o tamanho direto na notch.",
                            "Tip: drag either bottom corner of the open panel to resize it right in the notch."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("Liquid Glass", "Liquid Glass")) {
                Toggle(L10n.t("Vidro no painel aberto", "Glass on the open panel"), isOn: $settings.expandedGlass)
                    .disabled(!AppearanceSettings.supportsGlass)
                Text(!AppearanceSettings.supportsGlass
                     ? L10n.t("Requer macOS 26 ou posterior.", "Requires macOS 26 or later.")
                     : L10n.t("O painel aberto ganha o vidro do macOS; a opacidade abaixo vira a tinta escura sobre ele. A notch recolhida continua preta.",
                              "The open panel gets the macOS glass; the opacity below becomes the dark tint over it. The collapsed notch stays black."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("Opacidade do fundo", "Background opacity")) {
                slider(L10n.t("Painel aberto", "Open panel"), value: $settings.expandedOpacity, range: 0...1) { "\(Int(($0 * 100).rounded()))%" }
                slider(L10n.t("Notch retraída", "Collapsed notch"), value: $settings.collapsedOpacity, range: 0...1) { "\(Int(($0 * 100).rounded()))%" }
                Text(reduceTransparency
                     ? L10n.t("O macOS está com Reduzir Transparência ativo. Suas preferências valem ao desativá-lo.", "Reduce Transparency is on in macOS. Your preferences apply once it's turned off.")
                     : L10n.t("Texto e controles continuam opacos; só o fundo muda.", "Text and controls stay opaque; only the background changes."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Button(L10n.t("Restaurar aparência padrão", "Restore default appearance")) {
                    settings.restore()
                    theme.accent = .mint
                }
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
                Toggle(L10n.t("Acompanhar agentes de código", "Track coding agents"), isOn: Binding(get: { preferences.isEnabled },
                                                                     set: { agents.setEnabled($0) }))
                LabeledContent(L10n.t("Servidor local", "Local server")) {
                    switch agents.serverState {
                    case .ready: Text(L10n.t("Ativo em 127.0.0.1:\(String(AgentHookConfig.port))", "Running on 127.0.0.1:\(String(AgentHookConfig.port))")).foregroundStyle(.secondary)
                    case .starting: Text(L10n.t("Iniciando…", "Starting…")).foregroundStyle(.secondary)
                    case .stopped: Text(L10n.t("Desligado", "Off")).foregroundStyle(.secondary)
                    case .failed(let message): Text(message).foregroundStyle(.orange)
                    }
                }
            } footer: {
                Text(L10n.t("O Nimbo recebe os eventos pelos hooks oficiais e só escuta neste Mac. Nada sai do computador.", "Nimbo receives events through the official hooks and only listens on this Mac. Nothing leaves your computer."))
            }
            Section(L10n.t("Conexões", "Connections")) {
                ForEach(AgentKind.allCases, id: \.self) { agent in connectionRow(agent) }
                if let message = agents.setupMessage {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
                Text(L10n.t("Conectar adiciona hooks do Nimbo às configurações do agente, sem mexer nos de outros apps. "
                            + "Uma cópia do arquivo fica salva com a extensão .nimbo-backup. Sessões já abertas aparecem a partir da próxima ação.",
                            "Connecting adds Nimbo's hooks to the agent's settings without touching other apps' hooks. "
                            + "A copy of the file is saved with the .nimbo-backup extension. Sessions already open show up from their next action."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("Permissões", "Permissions")) {
                Toggle(L10n.t("Pedir permissões na notch", "Ask for permissions in the notch"), isOn: $preferences.permissionCards)
                Text(L10n.t("Permitir ou negar ferramentas do Claude Code e do Codex sem ir ao terminal. Desligado, o agente pergunta no próprio terminal. "
                            + "Se o Clawd on Desk também estiver aberto, desligue as bolhas de permissão dele para não receber o pedido duas vezes.",
                            "Allow or deny Claude Code and Codex tools without going to the terminal. When off, the agent asks in its own terminal. "
                            + "If Clawd on Desk is also open, turn off its permission bubbles so you don't get each request twice."))
                    .font(.caption).foregroundStyle(.secondary)
                Toggle(L10n.t("Abrir a notch quando um agente pedir atenção", "Open the notch when an agent needs attention"), isOn: $preferences.expandOnAttention)
            }
            Section(L10n.t("Avisos", "Alerts")) {
                Toggle(L10n.t("Som ao concluir uma tarefa", "Sound when a task finishes"), isOn: $preferences.soundOnDone)
                Toggle(L10n.t("Som ao pedir permissão", "Sound when asking permission"), isOn: $preferences.soundOnAttention)
                Toggle(L10n.t("Não perturbe", "Do Not Disturb"), isOn: Binding(get: { preferences.doNotDisturb }, set: { agents.setDoNotDisturb($0) }))
                Text(L10n.t("Não perturbe silencia os sons, não abre a notch e deixa as permissões no terminal.", "Do Not Disturb mutes sounds, keeps the notch closed and leaves permissions in the terminal."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("Mascote", "Mascot")) {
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
                Toggle(L10n.t("Mostrar o mascote na notch, mesmo recolhida", "Show the mascot in the notch, even when collapsed"), isOn: $preferences.mascotInNotch)
                Toggle(L10n.t("Animar o mascote na notch", "Animate the mascot in the notch"), isOn: $preferences.animateInNotch)
                    .disabled(!preferences.mascotInNotch)
                Toggle(L10n.t("Olhos seguem o cursor", "Eyes follow the cursor"), isOn: $preferences.eyeTracking)
                Picker(L10n.t("Cochilar depois de", "Nap after"), selection: Binding(get: { preferences.sleepAfter }, set: { agents.setSleepAfter($0) })) {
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
        case .thinking: L10n.t("Pensando", "Thinking")
        case .typing: L10n.t("Trabalhando", "Working")
        case .juggling: L10n.t("Subagentes", "Subagents")
        case .attention: L10n.t("Atenção", "Attention")
        case .happy: L10n.t("Concluído", "Done")
        case .sleeping: L10n.t("Dormindo", "Sleeping")
        default: ""
        }
    }

    @ViewBuilder private func connectionRow(_ agent: AgentKind) -> some View {
        let status = agents.hookStatus[agent] ?? .notInstalled
        LabeledContent {
            HStack {
                switch status {
                case .installed:
                    Label(L10n.t("Conectado", "Connected"), systemImage: "checkmark.circle.fill").foregroundStyle(Palette.accent)
                    Button(L10n.t("Desconectar", "Disconnect")) { agents.disconnect(agent) }
                case .partial:
                    Label(L10n.t("Incompleto", "Incomplete"), systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                    Button(L10n.t("Reparar", "Repair")) { agents.connect(agent) }
                case .notInstalled:
                    Button(L10n.t("Conectar", "Connect")) { agents.connect(agent) }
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
        guard AgentHookSetup.isAgentPresent(agent) else { return L10n.t("Não encontrado neste Mac", "Not found on this Mac") }
        if agent == .codex, !AgentHookSetup.codexHooksEnabled { return L10n.t("~/.codex/hooks.json · hooks desligados no config.toml", "~/.codex/hooks.json · hooks disabled in config.toml") }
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
            Section(L10n.t("Sessão de foco", "Focus session")) {
                Picker(L10n.t("Duração", "Duration"), selection: Binding(get: { Int(timer.session.duration / 60) },
                                                     set: { timer.reset(minutes: $0) })) {
                    ForEach([15, 25, 50], id: \.self) { Text(L10n.t("\($0) minutos", "\($0) minutes")).tag($0) }
                    if ![15, 25, 50].contains(Int(timer.session.duration / 60)) {
                        Text(L10n.t("\(Int(timer.session.duration / 60)) minutos", "\(Int(timer.session.duration / 60)) minutes")).tag(Int(timer.session.duration / 60))
                    }
                }
                .disabled(timer.isRunning)
                Toggle(L10n.t("Som ao concluir", "Sound when finished"), isOn: $preferences.focusSound)
                LabeledContent(L10n.t("Sessões concluídas hoje", "Sessions completed today"), value: "\(timer.completedToday)")
            }
            Section(L10n.t("Energia", "Power")) {
                Toggle(L10n.t("Manter o Mac acordado", "Keep the Mac awake"), isOn: Binding(get: { power.keepingAwake }, set: { _ in power.toggleAwake() }))
                Text(L10n.t("Evita o repouso automático enquanto o Nimbo estiver aberto. Fechar a tampa ou escolher Repousar continua funcionando.", "Prevents automatic sleep while Nimbo is open. Closing the lid or choosing Sleep still works."))
                    .font(.caption).foregroundStyle(.secondary)
                if let error = power.error { Text(error).font(.caption).foregroundStyle(.orange) }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Resumo

private struct OverviewSettingsView: View {
    var model: AppModel
    @Bindable var preferences: NimboPreferences

    /// Linhas que cabem no painel no tamanho atual, como no próprio Resumo.
    private var maxRows: Int {
        OverviewGrid.maxRows(forHeight: model.geometry.bodyHeight - 100,
                             spacing: model.geometry.expandedWidth < 520 ? 8 : 10)
    }

    var body: some View {
        Form {
            Section {
                ForEach(OverviewWidgetKind.allCases) { kind in row(kind) }
                Button(L10n.t("Restaurar layout padrão", "Reset Layout")) {
                    preferences.overviewWidgets = OverviewGrid.defaultWidgets
                }
                .disabled(preferences.overviewWidgets == OverviewGrid.defaultWidgets)
            } header: {
                Text(L10n.t("Widgets", "Widgets"))
            } footer: {
                Text(L10n.t("No Resumo, arraste um widget para mudar de lugar e o canto de baixo dele para mudar o tamanho. O botão direito tem tamanhos prontos, remover e adicionar. Cada widget mostra o que cabe no tamanho escolhido, sem rolar.",
                            "In the Overview, drag a widget to move it and its bottom corner to resize it. Right-click for preset sizes, removing and adding. Each widget shows what fits its size, without scrolling."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ kind: OverviewWidgetKind) -> some View {
        let widgets = preferences.overviewWidgets
        let current = widgets.first { $0.kind == kind }
        return HStack(spacing: 10) {
            Label(kind.title, systemImage: kind.symbol).opacity(current == nil ? 0.45 : 1)
            Spacer(minLength: 8)
            if let current {
                Picker(L10n.t("Tamanho de \(kind.title)", "\(kind.title) size"), selection: Binding(
                    get: { current.span },
                    set: { span in
                        if let next = OverviewGrid.resizing(kind, to: span, in: preferences.overviewWidgets, maxRows: maxRows) {
                            preferences.overviewWidgets = next
                        }
                    })) {
                    ForEach(WidgetSpan.presets, id: \.self) { span in
                        Text("\(span.title) (\(span.columns) × \(span.rows))").tag(span)
                            .disabled(span != current.span
                                      && OverviewGrid.resizing(kind, to: span, in: widgets, maxRows: maxRows) == nil)
                    }
                    if !WidgetSpan.presets.contains(current.span) {
                        Text("\(current.span.columns) × \(current.span.rows)").tag(current.span)
                    }
                }
                .labelsHidden().fixedSize()
            }
            Toggle(isOn: Binding(
                get: { current != nil },
                set: { on in
                    preferences.overviewWidgets = on
                        ? OverviewGrid.adding(kind, to: preferences.overviewWidgets, maxRows: maxRows)
                        : OverviewGrid.removing(kind, from: preferences.overviewWidgets)
                })) { EmptyView() }
                .toggleStyle(.switch).controlSize(.small).labelsHidden()
                .accessibilityLabel(L10n.t("Mostrar \(kind.title) no Resumo", "Show \(kind.title) in the Overview"))
        }
    }
}

// MARK: - Calendário

private struct CalendarSettingsView: View {
    @Bindable var calendar: CalendarService

    private var sources: [String] { Array(Set(calendar.calendars.map(\.source))).sorted() }

    var body: some View {
        Form {
            Section(L10n.t("Acesso", "Access")) {
                LabeledContent(L10n.t("Calendário do macOS", "macOS Calendar")) {
                    switch calendar.access {
                    case .granted:
                        Label(L10n.t("Conectado", "Connected"), systemImage: "checkmark.circle.fill").foregroundStyle(Palette.accent)
                    case .notDetermined:
                        Button(L10n.t("Conectar", "Connect")) { Task { await calendar.connect() } }
                            .disabled(calendar.isRequesting)
                    case .denied, .writeOnly:
                        Button(L10n.t("Abrir Ajustes do Sistema", "Open System Settings")) { calendar.openPrivacySettings() }
                    case .restricted:
                        Text(L10n.t("Bloqueado neste Mac", "Blocked on this Mac")).foregroundStyle(.secondary)
                    }
                }
                if let message = calendar.message { Text(message).font(.caption).foregroundStyle(.orange) }
                Text(accessDetail).font(.caption).foregroundStyle(.secondary)
            }
            if calendar.access == .granted {
                if calendar.calendars.isEmpty {
                    Section(L10n.t("Calendários", "Calendars")) {
                        Text(L10n.t("Nenhum calendário neste Mac. Adicione uma conta no app Calendário.",
                                    "No calendars on this Mac. Add an account in the Calendar app."))
                            .foregroundStyle(.secondary)
                        Button(L10n.t("Abrir o app Calendário", "Open the Calendar app")) { calendar.openCalendarApp() }
                    }
                }
                ForEach(sources, id: \.self) { source in
                    Section(source.isEmpty ? L10n.t("Calendários", "Calendars") : source) {
                        ForEach(calendar.calendars.filter { $0.source == source }) { info in
                            Toggle(isOn: Binding(get: { !calendar.hiddenCalendarIDs.contains(info.id) },
                                                 set: { calendar.setCalendar(info.id, visible: $0) })) {
                                HStack(spacing: 8) {
                                    Circle().fill(info.color.color).frame(width: 9, height: 9)
                                    Text(info.title)
                                }
                            }
                        }
                    }
                }
                Section(L10n.t("Mostrar", "Show")) {
                    Toggle(L10n.t("Eventos de dia todo", "All-day events"), isOn: $calendar.showAllDay)
                    Toggle(L10n.t("Convites que recusei", "Invitations I declined"), isOn: $calendar.showDeclined)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { calendar.refreshAccess() }
    }

    private var accessDetail: String {
        switch calendar.access {
        case .granted, .notDetermined:
            L10n.t("O Nimbo lê os eventos do app Calendário (iCloud, Google, Exchange e outras contas do Mac) para a aba Calendário e o widget do Resumo. Ele não cria nem muda eventos, e nada sai do Mac. Links de videochamada (Zoom, Meet, Teams…) viram um botão Entrar.",
                   "Nimbo reads events from the Calendar app (iCloud, Google, Exchange and other accounts on this Mac) for the Calendar tab and the Overview widget. It never creates or changes events, and nothing leaves your Mac. Video call links (Zoom, Meet, Teams…) become a Join button.")
        case .denied:
            L10n.t("O acesso foi negado. Libere o Nimbo em Ajustes do Sistema → Privacidade e Segurança → Calendários.",
                   "Access was denied. Allow Nimbo in System Settings → Privacy & Security → Calendars.")
        case .writeOnly:
            L10n.t("O acesso atual só permite adicionar eventos. Escolha Acesso Total para o Nimbo ler a agenda.",
                   "The current access only allows adding events. Choose Full Access so Nimbo can read your calendar.")
        case .restricted:
            L10n.t("Um perfil de gestão deste Mac não permite o acesso ao calendário.",
                   "A management profile on this Mac doesn't allow calendar access.")
        }
    }
}

// MARK: - Música

private struct MusicSettingsView: View {
    var music: MusicService

    var body: some View {
        Form {
            Section("Player") {
                Picker(L10n.t("Player principal", "Main player"), selection: Binding(get: { music.player }, set: { music.select($0) })) {
                    ForEach(MusicPlayer.allCases) { Text($0.name).tag($0) }
                }
                LabeledContent(L10n.t("Estado", "Status")) {
                    if !music.isRunning { Text(L10n.t("\(music.player.name) fechado", "\(music.player.name) is closed")).foregroundStyle(.secondary) }
                    else if music.isAuthorized { Text(L10n.t("Conectado", "Connected")).foregroundStyle(.secondary) }
                    else { Button(L10n.t("Conectar", "Connect")) { Task { await music.connect() } }.disabled(music.isBusy) }
                }
                if let message = music.message { Text(message).font(.caption).foregroundStyle(.orange) }
            }
            Section {
                Text(L10n.t("O Nimbo usa a permissão de Automação do macOS para ler a faixa e enviar play/pause. "
                            + "Ele nunca abre o player nem inicia a reprodução sozinho.",
                            "Nimbo uses the macOS Automation permission to read the track and send play/pause. "
                            + "It never opens the player or starts playback on its own."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Clima

private struct WeatherSettingsView: View {
    var weather: WeatherService
    @State private var query = ""
    @State private var results: [WeatherLocation] = []
    @State private var searching = false
    @State private var searchError: String?

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section(L10n.t("Local", "Location")) {
                LabeledContent(L10n.t("Cidade", "City")) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(weather.location.name)
                        if !weather.location.detail.isEmpty {
                            Text(weather.location.detail).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                TextField(L10n.t("Buscar cidade", "Search for a city"), text: $query,
                          prompt: Text(L10n.t("Nome da cidade", "City name")))
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { if let first = results.first { choose(first) } }
                if searching {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(L10n.t("Buscando…", "Searching…")).foregroundStyle(.secondary)
                    }
                } else if let searchError {
                    Text(searchError).font(.caption).foregroundStyle(.orange)
                } else if trimmedQuery.count >= 2 && results.isEmpty {
                    Text(L10n.t("Nenhuma cidade encontrada.", "No cities found.")).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(results) { result in
                    Button { choose(result) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.name)
                                if !result.detail.isEmpty {
                                    Text(result.detail).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if result.id == weather.location.id {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .task(id: trimmedQuery) { await search(trimmedQuery) }
            Section(L10n.t("Previsão", "Forecast")) {
                LabeledContent(L10n.t("Atualização", "Updates"), value: L10n.t("A cada 20 minutos", "Every 20 minutes"))
                if let updated = weather.updatedAt {
                    LabeledContent(L10n.t("Última atualização", "Last updated")) { Text(updated, style: .relative) }
                }
                Button(weather.isLoading ? L10n.t("Atualizando…", "Updating…") : L10n.t("Atualizar agora", "Update now")) { Task { await weather.refresh(force: true) } }
                    .disabled(weather.isLoading)
                if let error = weather.error { Text(error).font(.caption).foregroundStyle(.orange) }
            }
            Section {
                Text(L10n.t("Dados do Open-Meteo (CC BY 4.0). A busca envia só o nome digitado; o Nimbo não pede a sua localização.", "Data from Open-Meteo (CC BY 4.0). Search sends only the name you type; Nimbo doesn't ask for your location."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func choose(_ location: WeatherLocation) {
        weather.setLocation(location)
        query = ""
        results = []
    }

    /// Espera a pessoa parar de digitar; a `.task(id:)` cancela a busca anterior a cada letra.
    private func search(_ text: String) async {
        searchError = nil
        guard text.count >= 2 else { results = []; searching = false; return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        searching = true
        defer { if !Task.isCancelled { searching = false } }
        do {
            let found = try await weather.searchLocations(text)
            guard !Task.isCancelled else { return }
            results = found
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            searchError = L10n.t("Não foi possível buscar agora. Verifique a conexão.", "Couldn't search right now. Check your connection.")
        }
    }
}

// MARK: - Atualizações

private struct UpdateSettingsView: View {
    @Bindable var updater: Updater

    var body: some View {
        Form {
            Section(L10n.t("Versão", "Version")) {
                LabeledContent(L10n.t("Instalada", "Installed"), value: updater.currentVersionText)
                status
                HStack {
                    Button(L10n.t("Verificar agora", "Check now")) { Task { await updater.check() } }
                        .disabled(isBusy)
                    if case .available(let offer) = updater.state {
                        Button(L10n.t("Atualizar para \(offer.version) e reabrir", "Update to \(offer.version) and relaunch")) {
                            Task { await updater.install() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            if let offer = updater.offer {
                Section(L10n.t("Novidades da \(offer.version)", "What's new in \(offer.version)")) {
                    if let notes = offer.notes {
                        Text(notes).font(.callout).textSelection(.enabled)
                    }
                    Link(L10n.t("Ver release no GitHub", "View release on GitHub"), destination: offer.notesURL)
                }
            }
            Section(L10n.t("Automático", "Automatic")) {
                Toggle(L10n.t("Procurar atualizações sozinho", "Check for updates automatically"), isOn: $updater.automaticallyChecks)
                Text(L10n.t("Ao abrir e a cada 6 horas, nas releases de \(Updater.repository) no GitHub. Nada é instalado sem você pedir.",
                            "At launch and every 6 hours, from the \(Updater.repository) releases on GitHub. Nothing installs until you ask."))
                    .font(.caption).foregroundStyle(.secondary)
                if let last = updater.lastCheck {
                    Text(L10n.t("Última verificação: \(last.formatted(date: .abbreviated, time: .shortened))",
                                "Last checked: \(last.formatted(date: .abbreviated, time: .shortened))"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var isBusy: Bool {
        switch updater.state {
        case .checking, .installing: true
        default: false
        }
    }

    @ViewBuilder private var status: some View {
        switch updater.state {
        case .idle:
            EmptyView()
        case .checking:
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L10n.t("Procurando…", "Checking…")) }
        case .upToDate:
            Label(L10n.t("Você está na versão mais recente.", "You're up to date."), systemImage: "checkmark.circle")
                .foregroundStyle(.secondary)
        case .available(let offer):
            Label(L10n.t("Versão \(offer.version) disponível.", "Version \(offer.version) available."), systemImage: "arrow.down.circle.fill")
                .foregroundStyle(Palette.accent)
        case .installing(let offer):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(L10n.t("Baixando e instalando \(offer.version)… o Nimbo vai reabrir sozinho.",
                            "Downloading and installing \(offer.version)… Nimbo will relaunch on its own."))
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        }
    }
}

// MARK: - Sobre

private struct AboutView: View {
    var openWelcome: () -> Void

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
            Text(L10n.t("Versão \(version)", "Version \(version)")).foregroundStyle(.secondary)
            Text(L10n.t("Uma notch mais tranquila para o Mac. Local, sem conta e sem telemetria.", "A calmer notch for your Mac. Local, no account, no telemetry."))
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text(L10n.t("Volume por app baseado no projeto volume_mixer. Acompanhamento de agentes inspirado no Clawd on Desk, com mascote e código próprios.", "Per-app volume based on the volume_mixer project. Agent tracking inspired by Clawd on Desk, with its own mascot and code."))
                .font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 420)
            Button(L10n.t("Ver as boas-vindas de novo", "Show the Welcome Tour")) { openWelcome() }
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }
}
