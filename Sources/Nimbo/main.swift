import AppKit
import NimboCore
import NimboMixer

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var model: AppModel!
    private var controller: PanelController!
    private var statusItem: NSStatusItem!
    private var pinItem: NSMenuItem!
    private var quietItem: NSMenuItem!
    private var settings: SettingsWindowController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One panel and one IOKit listener per process, even if opened from Finder twice.
        if let identifier = Bundle.main.bundleIdentifier {
            let other = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
                .first { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if let other { other.activate(); NSApp.terminate(nil); return }
        }
        model = AppModel()
        controller = PanelController(model: model)
        settings = SettingsWindowController(model: model)
        model.openSettings = { [weak self] section in self?.settings.show(section) }
        installApplicationMenu()
        installMenu()
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(hide), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(hide), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        controller.show()
        // Introduce the app once; subsequent launches keep the notch compact.
        if !UserDefaults.standard.bool(forKey: "onboarding.seen") {
            model.expand()
            UserDefaults.standard.set(true, forKey: "onboarding.seen")
        }
    }

    /// A raw AppKit accessory app still needs the responder-chain menu commands.
    /// Without them, standard shortcuts such as Cmd+A and Cmd+V don't reach TextEditor.
    private func installApplicationMenu() {
        let main = NSMenu()
        let applicationItem = NSMenuItem()
        main.addItem(applicationItem)
        let applicationMenu = NSMenu(title: "Nimbo")
        applicationMenu.addItem(item("Ajustes…", action: #selector(openSettings), key: ","))
        applicationMenu.addItem(.separator())
        applicationMenu.addItem(item("Sair do Nimbo", action: #selector(quit), key: "q"))
        applicationItem.submenu = applicationMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "Editar")
        for (title, action, key) in [
            ("Desfazer", "undo:", "z"), ("Refazer", "redo:", "Z"),
            ("Recortar", "cut:", "x"), ("Copiar", "copy:", "c"),
            ("Colar", "paste:", "v"), ("Selecionar Tudo", "selectAll:", "a"),
        ] {
            edit.addItem(NSMenuItem(title: title, action: Selector(action), keyEquivalent: key))
        }
        editItem.submenu = edit
        NSApp.mainMenu = main
    }

    private func installMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "cloud", accessibilityDescription: "Nimbo")
        statusItem.button?.image?.isTemplate = true
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(item("Abrir Nimbo", action: #selector(open), key: "n"))
        pinItem = item("Manter painel aberto", action: #selector(togglePin))
        menu.addItem(pinItem)
        menu.addItem(.separator())
        quietItem = item("Não perturbe", action: #selector(toggleQuiet))
        menu.addItem(quietItem)
        menu.addItem(item("Ajustes…", action: #selector(openSettings), key: ","))
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let info = NSMenuItem(title: "Nimbo · \(version)", action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        menu.addItem(item("Sair do Nimbo", action: #selector(quit), key: "q"))
        statusItem.menu = menu
    }

    private func item(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        pinItem.state = model.isPinned ? .on : .off
        quietItem.state = model.agents.preferences.doNotDisturb ? .on : .off
    }
    @objc private func open() { controller.open() }
    @objc private func togglePin() { model.togglePin() }
    @objc private func openSettings() { settings.show(.general) }
    @objc private func toggleQuiet() { model.agents.setDoNotDisturb(!model.agents.preferences.doNotDisturb) }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func screensChanged() { controller.layout() }
    @objc private func hide() { controller.hide() }
    @objc private func didWake() {
        model.focus.refresh()
        model.power.refresh()
        controller.show()
        Task { await model.weather.refresh(); await model.music.refresh() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller.open()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        model?.stop()
        controller?.stop()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
}

// `--list` / `--diagnose <bundle ID>`: diagnóstico do mixer, sem abrir o painel.
MixerCommandLine.runIfRequested()

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
