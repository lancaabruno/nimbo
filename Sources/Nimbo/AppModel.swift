import AppKit
import Observation
import NimboCore

enum NotchTab: String, CaseIterable {
    case focus = "Foco", files = "Arquivos", notes = "Notas"
    var symbol: String {
        switch self { case .focus: "circle.dotted"; case .files: "tray"; case .notes: "note.text" }
    }
}

@MainActor @Observable
final class AppModel {
    let focus = FocusTimer()
    let power = PowerMonitor()
    let shelf = FileShelf()
    var tab: NotchTab = .focus
    var isExpanded = false
    var isPinned = false
    var isDropTargeted = false
    var geometry = NotchGeometry(screenWidth: 1512, cameraWidth: 180, cameraHeight: 32)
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
        guard force || (!isPinned && !shelf.isChoosing && !isDropTargeted) else { return }
        collapseTask?.cancel()
        guard isExpanded else { return }
        isExpanded = false
        expansionChanged?()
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

    func stop() { collapseTask?.cancel(); focus.stopTicking(); power.stop() }
}
