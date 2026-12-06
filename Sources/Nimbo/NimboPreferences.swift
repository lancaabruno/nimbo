import Foundation
import Observation
import ServiceManagement

/// Preferências gerais do Nimbo (as de cada recurso ficam no próprio serviço).
@MainActor @Observable
final class NimboPreferences {
    /// Abrir a notch ao passar o mouse. Desligado, abre só com clique (em tela cheia o hover continua).
    var hoverToExpand: Bool { didSet { UserDefaults.standard.set(hoverToExpand, forKey: "general.hoverToExpand") } }
    /// Tempo com o mouse fora antes de recolher.
    var collapseDelay: Double { didSet { UserDefaults.standard.set(collapseDelay, forKey: "general.collapseDelay") } }
    var hiddenTabs: Set<String> { didSet { UserDefaults.standard.set(hiddenTabs.sorted(), forKey: "general.hiddenTabs") } }
    var startTab: String { didSet { UserDefaults.standard.set(startTab, forKey: "general.startTab") } }
    var focusSound: Bool { didSet { UserDefaults.standard.set(focusSound, forKey: "focus.sound") } }
    var showTagline: Bool { didSet { UserDefaults.standard.set(showTagline, forKey: "general.showTagline") } }
    private(set) var launchAtLoginStatus: SMAppService.Status = .notRegistered
    private(set) var launchAtLoginError: String?

    static let collapseChoices: [Double] = [0.25, 0.45, 0.8, 1.5]

    init() {
        let d = UserDefaults.standard
        hoverToExpand = d.object(forKey: "general.hoverToExpand") as? Bool ?? true
        let delay = d.double(forKey: "general.collapseDelay")
        collapseDelay = Self.collapseChoices.contains(delay) ? delay : 0.45
        hiddenTabs = Set(d.stringArray(forKey: "general.hiddenTabs") ?? [])
        startTab = d.string(forKey: "general.startTab") ?? ""
        focusSound = d.object(forKey: "focus.sound") as? Bool ?? true
        showTagline = d.object(forKey: "general.showTagline") as? Bool ?? true
        refreshLaunchAtLogin()
    }

    var launchAtLogin: Bool { launchAtLoginStatus == .enabled || launchAtLoginStatus == .requiresApproval }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = "O macOS não aceitou o pedido. Instale o Nimbo na pasta Aplicativos e tente de novo."
        }
        refreshLaunchAtLogin()
    }

    func openLoginItemsSettings() { SMAppService.openSystemSettingsLoginItems() }

    func refreshLaunchAtLogin() { launchAtLoginStatus = SMAppService.mainApp.status }
}
