import AppKit
import Observation
import NimboCore
import NimboMixer

enum NotchTab: String, CaseIterable {
    case focus = "Foco", weather = "Clima", calendar = "Calendário", music = "Música", overview = "Resumo", volume = "Volume"
    case agents = "Agentes", files = "Arquivos", notes = "Notas"
    var symbol: String {
        switch self {
        case .agents: "sparkles"
        case .focus: "circle.dotted"
        case .weather: "cloud.sun"
        case .calendar: "calendar"
        case .music: "music.note"
        case .overview: "square.grid.2x2"
        case .volume: "slider.vertical.3"
        case .files: "tray"
        case .notes: "note.text"
        }
    }
    /// O rawValue fica em português porque é salvo nas preferências.
    var title: String {
        switch self {
        case .focus: L10n.t("Foco", "Focus")
        case .weather: L10n.t("Clima", "Weather")
        case .calendar: L10n.t("Calendário", "Calendar")
        case .music: L10n.t("Música", "Music")
        case .overview: L10n.t("Resumo", "Overview")
        case .volume: "Volume"
        case .agents: L10n.t("Agentes", "Agents")
        case .files: L10n.t("Arquivos", "Files")
        case .notes: L10n.t("Notas", "Notes")
        }
    }
}

@MainActor @Observable
final class AppModel {
    let focus = FocusTimer()
    let power = PowerMonitor()
    let shelf = FileShelf()
    let weather = WeatherService()
    let calendar = CalendarService()
    let music = MusicService()
    let mixer = MixerModel()
    let appearance = AppearanceSettings()
    let preferences = NimboPreferences()
    let agents = AgentMonitor()
    let updater = Updater()
    let indicators = SystemIndicators()
    var tab: NotchTab = .focus
    /// Como a próxima troca de aba anima (ver `select(_:zoomFrom:anchor:)`).
    var tabTransition: TabTransition = .none
    /// Onde cada widget do Resumo está, para a aba crescer a partir dele e voltar para ele.
    @ObservationIgnored var overviewWidgetFrames: [NotchTab: CGRect] = [:]
    @ObservationIgnored var overviewSize: CGSize = .zero
    /// Reabre a tela de boas-vindas (Ajustes → Sobre).
    @ObservationIgnored var openWelcome: (() -> Void)?
    var isExpanded = false
    private(set) var isFullscreen = false
    var isAnimating = false
    var isPinned = false
    /// Modo compacto: só a caixa da decisão do agente, mais estreita que o painel.
    private(set) var isNimbus = false
    private(set) var nimbusContentHeight: CGFloat = 150
    var isDropTargeted = false
    var geometry = NotchGeometry(screenWidth: 1512, cameraWidth: 180, cameraHeight: 32)
    var presentationWidth: CGFloat = 230
    var presentationHeight: CGFloat = 32
    var revealProgress: Double {
        min(1, max(0, (presentationHeight - geometry.headerHeight) / max(1, targetBodyHeight)))
    }

    static let nimbusPadding: (top: CGFloat, bottom: CGFloat, horizontal: CGFloat) = (6, 14, 16)

    // MARK: Conteúdo ao vivo

    /// O que está ao vivo agora, na ordem em que disputa o lugar ao lado da câmera. A tomada
    /// vem antes do foco porque é um aviso de segundos; as duas são atividades ao vivo.
    var activities: [NotchActivity] {
        var candidates: [NotchActivity] = []
        if power.isAnnouncingPower {
            candidates.append(NotchActivity(
                kind: .charging, priority: .liveActivity,
                symbol: power.onACPower ? "bolt.fill" : "bolt.slash.fill",
                detail: power.label,
                accessibilityLabel: power.onACPower
                    ? L10n.t("Na tomada, \(power.label)", "Plugged in, \(power.label)")
                    : L10n.t("Na bateria, \(power.label)", "On battery, \(power.label)")))
        }
        // Volume e brilho passam na frente de tudo; Bluetooth, foco do macOS e espelhamento
        // são avisos de segundos, como a tomada.
        candidates += indicators.activities
        if focus.isRunning {
            candidates.append(NotchActivity(
                kind: .focus, priority: .liveActivity, symbol: "circle.dotted.circle.fill",
                detail: focus.display,
                accessibilityLabel: L10n.t("Foco, faltam \(focus.display)", "Focus, \(focus.display) left")))
        }
        if let track = music.nowPlaying {
            candidates.append(NotchActivity(
                kind: .music, priority: .music, symbol: "music.note",
                accessibilityLabel: track.artist.isEmpty
                    ? L10n.t("Tocando \(track.title)", "Playing \(track.title)")
                    : L10n.t("Tocando \(track.title), de \(track.artist)", "Playing \(track.title) by \(track.artist)")))
        }
        if agents.preferences.isEnabled, agents.preferences.mascotInNotch {
            candidates.append(NotchActivity(
                kind: .agent, priority: .agents, symbol: "cloud.fill",
                accessibilityLabel: agents.statusLine))
        }
        return candidates
    }

    /// O conteúdo que fica com o lugar: atividade ao vivo, música e então agentes.
    var frontActivity: NotchActivity? { NotchActivityResolver.front(of: activities) }

    /// Símbolos fixos antes da bateria (foco do macOS, espelhamento); cada um cresce a notch
    /// dos dois lados, para a câmera continuar no centro.
    static let statusSymbolWidth: CGFloat = 22

    /// A notch recolhida cresce para caber o conteúdo ao vivo da vez, ou o item escolhido em
    /// Ajustes quando nada está ao vivo.
    var collapsedWidth: CGFloat {
        // A ilha mede o que está mostrando e cresce (ou encolhe) na medida certa.
        if appearance.notchStyle == .island {
            return geometry.islandWidth(leading: islandContent.leading, trailing: islandContent.trailing)
        }
        let symbols = CGFloat(statusSymbols(collapsed: true).count) * Self.statusSymbolWidth * 2
        let content = isLive ? (frontActivity?.collapsedExtraWidth ?? 0) : CollapsedDisplay.extraWidth(for: collapsedRotation)
        return min(geometry.expandedWidth, geometry.collapsedWidth + content + symbols)
    }

    /// Largura real do conteúdo de cada lado da câmera na ilha recolhida, medida pela view.
    private(set) var islandContent: (leading: CGFloat, trailing: CGFloat) = (22, 22)

    /// Só o visual recolhido conta: aberto, o lado direito mostra outra coisa (a bateria).
    func setIslandContent(leading: CGFloat? = nil, trailing: CGFloat? = nil) {
        guard revealProgress < 0.5 else { return }
        let next = (leading: (leading ?? islandContent.leading).rounded(.up),
                    trailing: (trailing ?? islandContent.trailing).rounded(.up))
        guard abs(next.leading - islandContent.leading) > 0.5 || abs(next.trailing - islandContent.trailing) > 0.5 else { return }
        islandContent = next
    }

    // MARK: Notch recolhida sem nada ao vivo

    /// Algo ao vivo ocupa o lado direito da câmera. O mascote dos agentes não ocupa.
    var isLive: Bool { frontActivity.map { $0.kind != .agent } ?? false }

    /// Itens que revezam na notch recolhida agora (um só, fora do modo revezar).
    var collapsedRotation: [CollapsedItem] {
        guard !isLive else { return [] }
        var available: Set<CollapsedItem> = [.battery, .timer, .date, .clock]
        if weather.forecast != nil { available.insert(.weather) }
        if indicators.focusMode != nil { available.insert(.focusMode) }
        return preferences.collapsedDisplay.rotation(cycleItems: preferences.collapsedCycleItems, available: available)
    }

    func collapsedItem(at date: Date) -> CollapsedItem? {
        CollapsedDisplay.current(of: collapsedRotation, at: date, interval: preferences.collapsedCycleInterval)
    }

    /// Com algo ao vivo, a bateria continua ao lado só se ela é o item escolhido, como antes.
    var batteryBesideLiveActivity: Bool { preferences.collapsedDisplay == .item(.battery) }

    /// Foco do macOS e espelhamento antes da bateria. Recolhida com o foco do macOS como item
    /// escolhido, o símbolo do foco não se repete.
    func statusSymbols(collapsed: Bool) -> [(symbol: String, label: String)] {
        let symbols = indicators.statusSymbols
        guard collapsed, collapsedRotation == [.focusMode], let mode = indicators.focusMode else { return symbols }
        return symbols.filter { $0.symbol != mode.symbol || $0.label != mode.name }
    }

    /// Avisos do sistema deixam a notch recolhida um pouco mais alta (5%) para respirar.
    var collapsedHeight: CGFloat {
        frontActivity?.collapsedHeight(header: geometry.headerHeight) ?? geometry.headerHeight
    }

    /// Altura da linha do cabeçalho: a da notch recolhida, ou a de sempre com o painel aberto.
    var headerRowHeight: CGFloat { isExpanded ? geometry.headerHeight : collapsedHeight }

    /// Chamado quando o conteúdo ao vivo muda de tamanho: a notch recolhida acompanha com a
    /// mesma mola da expansão, preservando a velocidade de um movimento em curso.
    func activityWidthChanged() {
        guard !isExpanded, abs(presentationWidth - collapsedWidth) > 0.5
                || abs(presentationHeight - collapsedHeight) > 0.5 else { return }
        expansionChanged?()
    }

    /// Um pouco mais estreito que o painel, mas com espaço para o mascote ao lado da câmera.
    var nimbusWidth: CGFloat {
        min(geometry.expandedWidth, max(geometry.collapsedWidth + 130, geometry.expandedWidth - 70))
    }

    private var nimbusBodyHeight: CGFloat {
        return min(nimbusMaxContentHeight, nimbusContentHeight) + Self.nimbusPadding.top + Self.nimbusPadding.bottom
    }

    private var targetBodyHeight: CGFloat { isNimbus ? nimbusBodyHeight : geometry.bodyHeight }
    /// Altura máxima do card do Nimbus antes de rolar.
    var nimbusMaxContentHeight: CGFloat { max(200, geometry.expandedHeight + 80) }

    /// Tamanho alvo da notch no estado atual (recolhida, Nimbus ou painel).
    var targetWidth: CGFloat {
        guard isExpanded else { return collapsedWidth }
        return isNimbus ? nimbusWidth : geometry.expandedWidth
    }
    var targetHeight: CGFloat {
        guard isExpanded else { return collapsedHeight }
        return geometry.headerHeight + targetBodyHeight
    }
    var backgroundOpacity: Double {
        appearance.collapsedOpacity + (appearance.expandedOpacity - appearance.collapsedOpacity) * revealProgress
    }
    var visibility: Double { FullscreenPolicy.visibility(isFullscreen: isFullscreen, revealProgress: revealProgress) }
    var note: String {
        didSet { UserDefaults.standard.set(note, forKey: "notes.text") }
    }
    @ObservationIgnored var expansionChanged: (() -> Void)?
    /// Abre a janela de Ajustes numa seção.
    @ObservationIgnored var openSettings: ((SettingsSection) -> Void)?
    @ObservationIgnored private var collapseTask: Task<Void, Never>?
    @ObservationIgnored private var isHovering = false
    /// Telas apagadas (repouso da tela ou tampa fechada): nada de animação.
    private(set) var displaysAsleep = false
    @ObservationIgnored private var sleepTokens: [NSObjectProtocol] = []

    init() {
        note = UserDefaults.standard.string(forKey: "notes.text") ?? ""
        if let start = NotchTab(rawValue: preferences.startTab), visibleTabs.contains(start) { tab = start }
        else { tab = visibleTabs.first ?? .focus }
        agents.onAttention = { [weak self] in self?.showAgents() }
        let center = NSWorkspace.shared.notificationCenter
        for (name, asleep) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false)] {
            sleepTokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.displaysAsleep = asleep }
            })
        }
        // Decisão respondida (aqui ou no terminal): fecha como se o ponteiro tivesse saído.
        agents.onDecisionsCleared = { [weak self] in
            guard let self else { return }
            // O Nimbus só existia para a decisão: fecha mesmo com o ponteiro em cima.
            if self.isNimbus && self.isExpanded { self.collapse(force: true) }
            else if !self.isHovering { self.hover(false) }
        }
        indicators.airDrop.onRequest = { [weak self] in self?.showNimbus() }
        indicators.airDrop.onCleared = { [weak self] in
            guard let self else { return }
            if self.isNimbus && self.isExpanded && !self.agents.needsDecision { self.collapse(force: true) }
            else if !self.isHovering { self.hover(false) }
        }
    }

    /// Algo espera sua resposta fora dos agentes (AirDrop): abre só o Nimbus, inclusive em tela
    /// cheia. Com o painel aberto, troca o painel pela caixa do pedido.
    func showNimbus() {
        collapseTask?.cancel()
        isNimbus = true
        isExpanded = true
        expansionChanged?()
    }

    /// Todas as abas, na ordem escolhida pelo usuário.
    var orderedTabs: [NotchTab] {
        TabOrder.resolve(saved: preferences.tabOrder, all: NotchTab.allCases.map(\.rawValue))
            .compactMap(NotchTab.init(rawValue:))
    }

    /// Abas na ordem, sem as que o usuário escondeu (sempre ao menos uma).
    var visibleTabs: [NotchTab] {
        let visible = orderedTabs.filter { !preferences.hiddenTabs.contains($0.rawValue) }
        return visible.isEmpty ? [.focus] : visible
    }

    func moveTab(_ tab: NotchTab, by offset: Int) {
        preferences.tabOrder = TabOrder.move(tab.rawValue, by: offset, in: orderedTabs.map(\.rawValue))
    }

    func setTab(_ tab: NotchTab, visible: Bool) {
        if visible { preferences.hiddenTabs.remove(tab.rawValue) }
        else if visibleTabs.count > 1 { preferences.hiddenTabs.insert(tab.rawValue) }
        ensureVisibleTab()
    }

    func restoreTabs() {
        preferences.tabOrder = []
        preferences.hiddenTabs = []
    }

    // MARK: Redimensionar pelo canto

    /// Arrastando o canto do painel aberto: ele não recolhe nem se o mouse sair.
    private(set) var isResizing = false
    @ObservationIgnored private var resizeStart: (mouse: CGPoint, width: Double, height: Double)?

    /// O painel cresce dos dois lados (fica centrado na câmera), então a largura anda o dobro do
    /// mouse e o canto acompanha o cursor. Posições em coordenadas de tela, que não mudam quando
    /// a janela muda de tamanho no meio do arrasto.
    func resize(to mouse: CGPoint, horizontalSign: Double) {
        if resizeStart == nil {
            resizeStart = (mouse, appearance.expandedWidth, appearance.expandedHeight)
            isResizing = true
        }
        guard let start = resizeStart else { return }
        let width = start.width + Double(mouse.x - start.mouse.x) * 2 * horizontalSign
        let height = start.height - Double(mouse.y - start.mouse.y)
        let clampedWidth = min(NotchGeometry.widthRange.upperBound, max(NotchGeometry.widthRange.lowerBound, width.rounded()))
        let clampedHeight = min(NotchGeometry.heightRange.upperBound, max(NotchGeometry.heightRange.lowerBound, height.rounded()))
        if clampedWidth != appearance.expandedWidth { appearance.expandedWidth = clampedWidth }
        if clampedHeight != appearance.expandedHeight { appearance.expandedHeight = clampedHeight }
    }

    func endResize() {
        resizeStart = nil
        isResizing = false
        if !isHovering { hover(false) }
    }

    // MARK: Arrumar os widgets do Resumo

    /// Arrastando ou redimensionando um widget: o painel não recolhe nem se o mouse sair.
    private(set) var isArranging = false

    func beginArranging() { isArranging = true }

    func endArranging() {
        guard isArranging else { return }
        isArranging = false
        if !isHovering { hover(false) }
    }

    /// Se a aba atual foi escondida, vai para a primeira visível.
    func ensureVisibleTab() {
        if !visibleTabs.contains(tab) { tab = visibleTabs.first ?? .focus }
    }

    /// Um agente espera uma decisão sua. Com a notch recolhida, abre só o Nimbus: a caixa do
    /// pedido, sem abas nem rodapé. Com o painel já aberto, vai para a aba Agentes.
    /// Abre inclusive em tela cheia: o agente está parado esperando você.
    func showAgents() {
        collapseTask?.cancel()
        if isExpanded && !isNimbus {
            if visibleTabs.contains(.agents) { tab = .agents }
            return
        }
        if visibleTabs.contains(.agents) { tab = .agents }
        guard !isExpanded else { return }
        isNimbus = true
        isExpanded = true
        expansionChanged?()
    }

    /// Troca o Nimbus pelo painel completo, na aba Agentes.
    func openFullPanel() {
        guard isNimbus else { return }
        isNimbus = false
        if visibleTabs.contains(.agents) { tab = .agents }
        expansionChanged?()
    }

    /// Altura medida do card do Nimbus; a notch acompanha quando o conteúdo muda.
    func setNimbusContentHeight(_ height: CGFloat) {
        guard height > 0, abs(height - nimbusContentHeight) > 0.5 else { return }
        nimbusContentHeight = height
        if isNimbus && isExpanded { expansionChanged?() }
    }

    func expand() {
        collapseTask?.cancel()
        guard !isExpanded else { return }
        isNimbus = false
        isExpanded = true
        expansionChanged?()
    }

    func collapse(force: Bool = false) {
        guard force || ((!isPinned || isFullscreen) && !shelf.isChoosing && !isDropTargeted && !isResizing
                        && !isArranging && !agents.needsDecision && indicators.airDrop.request == nil) else { return }
        collapseTask?.cancel()
        guard isExpanded else { return }
        isExpanded = false
        expansionChanged?()
    }

    func setFullscreen(_ enabled: Bool) {
        guard isFullscreen != enabled else { return }
        isFullscreen = enabled
        if enabled { collapse(force: true) }
    }

    func hover(_ inside: Bool) {
        isHovering = inside
        collapseTask?.cancel()
        if inside {
            if preferences.hoverToExpand || isFullscreen { expand() }
            return
        }
        let delay = preferences.collapseDelay
        collapseTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
            guard !Task.isCancelled else { return }
            self?.collapse()
        }
    }

    func togglePin() { isPinned.toggle(); if isPinned { expand() } }

    func stop() {
        collapseTask?.cancel()
        focus.stopTicking()
        power.stop()
        weather.stop()
        calendar.stop()
        music.stop()
        updater.stop()
        mixer.tearDownAllTaps()
        agents.stop()
        indicators.stop()
    }
}
