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
    private var animationTimer: Timer?
    private var widthSpring: NotchSpring?
    private var heightSpring: NotchSpring?
    private var animationStart: TimeInterval = 0
    private var animationDuration: TimeInterval = 0
    private var fullscreenMonitor: FullscreenMonitor?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var pointerInside: Bool?
    private var isPresented = false
    private var followTimer: Timer?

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
        model.expansionChanged = { [weak self] in self?.animateExpansion() }
        model.appearance.dimensionsChanged = { [weak self] in self?.layout() }
        layout()
        fullscreenMonitor = FullscreenMonitor(screenProvider: { [weak self] in self?.targetScreen }) { [weak self] fullscreen in
            guard let self else { return }
            panel.title = fullscreen ? L10n.t("Nimbo (tela cheia)", "Nimbo (full screen)") : "Nimbo"
            model.setFullscreen(fullscreen)
            updateMouseMonitoring()
        }
    }

    private var targetScreen: NSScreen? { NimboDisplay.target }

    func layout() {
        stopAnimation()
        guard let screen = targetScreen else { return }
        let cameraWidth: CGFloat
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            cameraWidth = max(0, right.minX - left.maxX)
        } else { cameraWidth = 0 }
        model.geometry = NotchGeometry(screenWidth: screen.frame.width, cameraWidth: cameraWidth,
                                       cameraHeight: screen.safeAreaInsets.top, screenHeight: screen.frame.height,
                                       expandedWidth: model.appearance.expandedWidth,
                                       expandedHeight: model.appearance.expandedHeight)
        render(width: model.targetWidth, height: model.targetHeight)
    }

    /// Leva o Nimbo para a tela escolhida nos Ajustes.
    func moveToChosenDisplay() {
        if NimboDisplay.choice != NimboDisplay.followPointer { NimboDisplay.followedID = nil }
        updateFollowing()
        layout()
        fullscreenMonitor?.refreshAndSettle()
    }

    /// No modo "seguir o mouse", confere a tela do cursor duas vezes por segundo (barato, sem monitor de eventos).
    private func updateFollowing() {
        guard isPresented, NimboDisplay.choice == NimboDisplay.followPointer else {
            followTimer?.invalidate()
            followTimer = nil
            return
        }
        followPointer()
        guard followTimer == nil else { return }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followPointer() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        followTimer = timer
    }

    /// Muda de tela só com a notch recolhida, para o painel aberto não fugir do cursor.
    private func followPointer() {
        guard !model.isExpanded, !model.isAnimating,
              let screen = NimboDisplay.pointerScreen, let id = NimboDisplay.identifier(of: screen),
              id != NimboDisplay.followedID else { return }
        NimboDisplay.followedID = id
        layout()
        fullscreenMonitor?.refreshAndSettle()
    }

    private func render(width: CGFloat, height: CGFloat) {
        guard let screen = targetScreen else { return }
        model.presentationWidth = width
        model.presentationHeight = height
        panel.setFrame(NSRect(x: screen.frame.midX - width / 2, y: screen.frame.maxY - height,
                              width: width, height: height), display: false)
        checkFullscreenPointer()
    }

    private func animateExpansion() {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            layout()
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - animationStart
        // Once the closing spring hits the camera boundary the rendered velocity is zero.
        // Do not carry an invisible undershoot into a quick reopen.
        let widthVelocity = model.presentationWidth > model.geometry.collapsedWidth ? widthSpring?.velocity(at: elapsed) ?? 0 : 0
        let heightVelocity = model.presentationHeight > model.geometry.headerHeight ? heightSpring?.velocity(at: elapsed) ?? 0 : 0
        animationTimer?.invalidate()
        let width = model.targetWidth
        let height = model.targetHeight
        // Slightly different responses give the silhouette a gentle, anchored wobble.
        widthSpring = NotchSpring(from: model.presentationWidth, to: width, initialVelocity: widthVelocity,
                                  damping: 12.5, frequency: 11)
        heightSpring = NotchSpring(from: model.presentationHeight, to: height, initialVelocity: heightVelocity,
                                   damping: 12, frequency: 10)
        animationStart = now
        animationDuration = model.isExpanded ? NotchSpring.expansionDuration : NotchSpring.collapseDuration
        model.isAnimating = true
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.animationTick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    private func animationTick() {
        guard let widthSpring, let heightSpring else { return }
        let elapsed = ProcessInfo.processInfo.systemUptime - animationStart
        if elapsed >= animationDuration {
            render(width: widthSpring.to, height: heightSpring.to)
            stopAnimation()
        } else {
            render(width: max(model.geometry.collapsedWidth, widthSpring.value(at: elapsed)),
                   height: max(model.geometry.headerHeight, heightSpring.value(at: elapsed)))
        }
    }

    func stopAnimation() {
        animationTimer?.invalidate()
        animationTimer = nil
        widthSpring = nil
        heightSpring = nil
        model.isAnimating = false
    }

    func show(activate: Bool = false) {
        isPresented = true
        if !model.isAnimating { layout() }
        fullscreenMonitor?.resume()
        updateMouseMonitoring()
        updateFollowing()
        panel.orderFrontRegardless()
        if activate { panel.makeKeyAndOrderFront(nil) }
    }

    func hide() {
        isPresented = false
        stopAnimation()
        fullscreenMonitor?.suspend()
        removeMouseMonitoring()
        updateFollowing()
        panel.orderOut(nil)
    }

    private func updateMouseMonitoring() {
        guard isPresented, model.isFullscreen else { removeMouseMonitoring(); return }
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if globalMouseMonitor == nil {
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkFullscreenPointer() }
            }
            localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
                MainActor.assumeIsolated { self?.checkFullscreenPointer() }
                return event
            }
        }
        checkFullscreenPointer()
    }

    private func checkFullscreenPointer() {
        guard isPresented, model.isFullscreen, let screen = targetScreen else { return }
        let hotspot = model.isExpanded ? panel.frame : NSRect(
            x: screen.frame.midX - model.geometry.collapsedWidth / 2,
            y: screen.frame.maxY - model.geometry.headerHeight,
            width: model.geometry.collapsedWidth, height: model.geometry.headerHeight
        )
        let inside = hotspot.contains(NSEvent.mouseLocation)
        guard pointerInside != inside else { return }
        pointerInside = inside
        model.hover(inside)
    }

    private func removeMouseMonitoring() {
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        globalMouseMonitor = nil
        localMouseMonitor = nil
        pointerInside = nil
    }

    func stop() {
        stopAnimation()
        fullscreenMonitor?.stop()
        removeMouseMonitoring()
        followTimer?.invalidate()
        followTimer = nil
    }

    func open() {
        model.expand()
        show(activate: true)
    }
}
