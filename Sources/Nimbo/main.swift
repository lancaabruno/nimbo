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
    private var openItem: NSMenuItem!
    private var settingsItem: NSMenuItem!
    private var updateItem: NSMenuItem!
    private var quitItem: NSMenuItem!
    private var settings: SettingsWindowController!
    private var onboarding: OnboardingWindowController!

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
        onboarding = OnboardingWindowController(model: model)
        model.openWelcome = { [weak self] in self?.onboarding.show() }
        onboarding.onClose = { [weak self] in self?.showNotch() }
        installApplicationMenu()
        installMenu()
        model.preferences.onLanguageChange = { [weak self] in
            self?.installApplicationMenu()
        }
        model.preferences.onDisplayChange = { [weak self] in self?.controller.moveToChosenDisplay() }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(hide), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(hide), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        // Boas-vindas uma vez (também para quem já usava): o produto e as permissões num lugar só.
        // Na primeira abertura a notch só aparece quando as boas-vindas fecham.
        if OnboardingWindowController.isDone { showNotch() } else { onboarding.show() }
    }

    /// Mostra a notch, mas nunca antes de as boas-vindas terminarem.
    private func showNotch() {
        guard OnboardingWindowController.isDone else { return }
        controller.show()
    }

    /// A raw AppKit accessory app still needs the responder-chain menu commands.
    /// Without them, standard shortcuts such as Cmd+A and Cmd+V don't reach TextEditor.
    private func installApplicationMenu() {
        let main = NSMenu()
        let applicationItem = NSMenuItem()
        main.addItem(applicationItem)
        let applicationMenu = NSMenu(title: "Nimbo")
        applicationMenu.addItem(item(L10n.t("Ajustes…", "Settings…"), action: #selector(openSettings), key: ","))
        applicationMenu.addItem(.separator())
        applicationMenu.addItem(item(L10n.t("Sair do Nimbo", "Quit Nimbo"), action: #selector(quit), key: "q"))
        applicationItem.submenu = applicationMenu

        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: L10n.t("Editar", "Edit"))
        for (title, action, key) in [
            (L10n.t("Desfazer", "Undo"), "undo:", "z"), (L10n.t("Refazer", "Redo"), "redo:", "Z"),
            (L10n.t("Recortar", "Cut"), "cut:", "x"), (L10n.t("Copiar", "Copy"), "copy:", "c"),
            (L10n.t("Colar", "Paste"), "paste:", "v"), (L10n.t("Selecionar Tudo", "Select All"), "selectAll:", "a"),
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
        openItem = item("", action: #selector(open), key: "n")
        menu.addItem(openItem)
        pinItem = item("", action: #selector(togglePin))
        menu.addItem(pinItem)
        menu.addItem(.separator())
        quietItem = item("", action: #selector(toggleQuiet))
        menu.addItem(quietItem)
        settingsItem = item("", action: #selector(openSettings), key: ",")
        menu.addItem(settingsItem)
        updateItem = item("", action: #selector(checkForUpdates))
        menu.addItem(updateItem)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let info = NSMenuItem(title: "Nimbo · \(version)", action: nil, keyEquivalent: "")
        info.isEnabled = false
        menu.addItem(info)
        quitItem = item("", action: #selector(quit), key: "q")
        menu.addItem(quitItem)
        statusItem.menu = menu
        updateMenuTitles()
    }

    private func updateMenuTitles() {
        openItem.title = L10n.t("Abrir Nimbo", "Open Nimbo")
        pinItem.title = L10n.t("Manter painel aberto", "Keep panel open")
        quietItem.title = L10n.t("Não perturbe", "Do Not Disturb")
        settingsItem.title = L10n.t("Ajustes…", "Settings…")
        if let offer = model.updater.offer {
            updateItem.title = L10n.t("Atualizar para \(offer.version)…", "Update to \(offer.version)…")
        } else {
            updateItem.title = L10n.t("Procurar atualizações…", "Check for Updates…")
        }
        quitItem.title = L10n.t("Sair do Nimbo", "Quit Nimbo")
    }

    private func item(_ title: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateMenuTitles()
        pinItem.state = model.isPinned ? .on : .off
        quietItem.state = model.agents.preferences.doNotDisturb ? .on : .off
    }
    /// Antes de concluir as boas-vindas, "Abrir Nimbo" traz a janela de boas-vindas de volta.
    @objc private func open() {
        guard OnboardingWindowController.isDone else { onboarding.show(); return }
        controller.open()
    }
    @objc private func togglePin() { model.togglePin() }
    @objc private func openSettings() { settings.show(.general) }
    @objc private func checkForUpdates() {
        settings.show(.updates)
        if model.updater.offer == nil { Task { await model.updater.check() } }
    }
    @objc private func toggleQuiet() { model.agents.setDoNotDisturb(!model.agents.preferences.doNotDisturb) }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func screensChanged() {
        model.preferences.refreshDisplays()
        controller.moveToChosenDisplay()
    }
    @objc private func hide() { controller.hide() }
    @objc private func didWake() {
        model.focus.refresh()
        model.power.refresh()
        showNotch()
        Task { await model.weather.refresh(); await model.music.refresh() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        open()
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
