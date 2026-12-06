import AppKit
import Observation
import NimboCore
import NimboMixer

enum NotchTab: String, CaseIterable {
    case focus = "Foco", weather = "Clima", music = "Música", volume = "Volume", agents = "Agentes"
    case files = "Arquivos", notes = "Notas"
    var symbol: String {
        switch self {
        case .agents: "sparkles"
        case .focus: "circle.dotted"
        case .weather: "cloud.sun"
        case .music: "music.note"
        case .volume: "slider.vertical.3"
        case .files: "tray"
        case .notes: "note.text"
        }
    }
}

@MainActor @Observable
final class AppModel {
    let focus = FocusTimer()
    let power = PowerMonitor()
    let shelf = FileShelf()
    let weather = WeatherService()
    let music = MusicService()
    let mixer = MixerModel()
    let appearance = AppearanceSettings()
    let preferences = NimboPreferences()
    let agents = AgentMonitor()
    var tab: NotchTab = .focus
    var isExpanded = false
    private(set) var isFullscreen = false
    var isAnimating = false
    var isPinned = false
    var isDropTargeted = false
    var geometry = NotchGeometry(screenWidth: 1512, cameraWidth: 180, cameraHeight: 32)
    var presentationWidth: CGFloat = 230
    var presentationHeight: CGFloat = 32
    var revealProgress: Double {
        min(1, max(0, (presentationHeight - geometry.headerHeight) / max(1, geometry.bodyHeight)))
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

    init() {
        note = UserDefaults.standard.string(forKey: "notes.text") ?? ""
        if let start = NotchTab(rawValue: preferences.startTab), visibleTabs.contains(start) { tab = start }
        else { tab = visibleTabs.first ?? .focus }
        agents.onAttention = { [weak self] in self?.showAgents() }
    }

    /// Abas na ordem, sem as que o usuário escondeu (sempre ao menos uma).
    var visibleTabs: [NotchTab] {
        let visible = NotchTab.allCases.filter { !preferences.hiddenTabs.contains($0.rawValue) }
        return visible.isEmpty ? [.focus] : visible
    }

    /// Se a aba atual foi escondida, vai para a primeira visível.
    func ensureVisibleTab() {
        if !visibleTabs.contains(tab) { tab = visibleTabs.first ?? .focus }
    }

    /// Um agente pede atenção: abre a notch na aba Agentes (se ela estiver visível).
    func showAgents() {
        guard !isFullscreen, visibleTabs.contains(.agents) else { return }
        tab = .agents
        expand()
    }

    func expand() {
        collapseTask?.cancel()
        guard !isExpanded else { return }
        isExpanded = true
        expansionChanged?()
    }

    func collapse(force: Bool = false) {
        guard force || ((!isPinned || isFullscreen) && !shelf.isChoosing && !isDropTargeted) else { return }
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
        music.stop()
        mixer.tearDownAllTaps()
        agents.stop()
    }
}
