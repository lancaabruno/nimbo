import AppKit
import Observation
import NimboCore
import NimboMixer

enum NotchTab: String, CaseIterable {
    case focus = "Foco", weather = "Clima", music = "Música", volume = "Volume", files = "Arquivos", notes = "Notas"
    var symbol: String {
        switch self {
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
    var tab: NotchTab = .focus
    var showsAppearance = false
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
    @ObservationIgnored private var collapseTask: Task<Void, Never>?

    init() { note = UserDefaults.standard.string(forKey: "notes.text") ?? "" }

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
        if inside { expand(); return }
        collapseTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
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
    }
}
