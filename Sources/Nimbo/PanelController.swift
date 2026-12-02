import AppKit
import SwiftUI
import NimboCore

final class NotchPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape?() } else { super.keyDown(with: event) }
    }
}

@MainActor
final class PanelController {
    let model: AppModel
    private let panel: NotchPanel

    init(model: AppModel) {
        self.model = model
        panel = NotchPanel(contentRect: .zero,
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        panel.title = "Nimbo"
        panel.identifier = NSUserInterfaceItemIdentifier("NimboNotch")
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.acceptsMouseMovedEvents = true
        panel.onEscape = { [weak model] in model?.collapse(force: true) }
        let hosting = NSHostingView(rootView: NotchView(model: model))
        hosting.sizingOptions = []
        panel.contentView = hosting
        model.expansionChanged = { [weak self] in self?.layout() }
        layout()
    }

    private var targetScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    func layout() {
        guard let screen = targetScreen else { return }
        let cameraWidth: CGFloat
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            cameraWidth = max(0, right.minX - left.maxX)
        } else { cameraWidth = 0 }
        model.geometry = NotchGeometry(screenWidth: screen.frame.width, cameraWidth: cameraWidth,
                                       cameraHeight: screen.safeAreaInsets.top)
        let width = model.isExpanded ? model.geometry.expandedWidth : model.geometry.collapsedWidth
        let height = model.isExpanded ? model.geometry.expandedHeight : model.geometry.headerHeight
        panel.setFrame(NSRect(x: screen.frame.midX - width / 2, y: screen.frame.maxY - height,
                              width: width, height: height), display: true)
    }

    func show(activate: Bool = false) {
        layout()
        panel.orderFrontRegardless()
        if activate { panel.makeKeyAndOrderFront(nil) }
    }

    func hide() { panel.orderOut(nil) }

    func open() {
        model.expand()
        show(activate: true)
    }
}
