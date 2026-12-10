import Foundation
import Observation
import ServiceManagement
import NimboCore

/// Preferências gerais do Nimbo (as de cada recurso ficam no próprio serviço).
@MainActor @Observable
final class NimboPreferences {
    /// Abrir a notch ao passar o mouse. Desligado, abre só com clique (em tela cheia o hover continua).
    var hoverToExpand: Bool { didSet { UserDefaults.standard.set(hoverToExpand, forKey: "general.hoverToExpand") } }
    /// Tempo com o mouse fora antes de recolher.
    var collapseDelay: Double { didSet { UserDefaults.standard.set(collapseDelay, forKey: "general.collapseDelay") } }
    var hiddenTabs: Set<String> { didSet { UserDefaults.standard.set(hiddenTabs.sorted(), forKey: "general.hiddenTabs") } }
    /// Ordem das abas (nomes salvos); vazia é a ordem padrão.
    var tabOrder: [String] { didSet { UserDefaults.standard.set(tabOrder, forKey: "general.tabOrder") } }
    var startTab: String { didSet { UserDefaults.standard.set(startTab, forKey: "general.startTab") } }
    /// Widgets do Resumo, na ordem, com o tamanho de cada um na grade.
    var overviewWidgets: [OverviewWidget] {
        didSet { UserDefaults.standard.set(OverviewGrid.encode(overviewWidgets), forKey: "overview.widgets.v1") }
    }
    var focusSound: Bool { didSet { UserDefaults.standard.set(focusSound, forKey: "focus.sound") } }
    var showTagline: Bool { didSet { UserDefaults.standard.set(showTagline, forKey: "general.showTagline") } }
    /// O que a notch recolhida mostra quando nada está ao vivo.
    var collapsedDisplay: CollapsedDisplay {
        didSet { UserDefaults.standard.set(collapsedDisplay.storage, forKey: "general.collapsedDisplay") }
    }
    var collapsedCycleItems: Set<CollapsedItem> {
        didSet { UserDefaults.standard.set(collapsedCycleItems.map(\.rawValue).sorted(), forKey: "general.collapsedCycleItems") }
    }
    var collapsedCycleInterval: Double {
        didSet { UserDefaults.standard.set(collapsedCycleInterval, forKey: "general.collapsedCycleInterval") }
    }
    /// Idioma escolhido; `nil` segue o idioma do macOS.
    var languageChoice: AppLanguage? {
        didSet {
            UserDefaults.standard.set(languageChoice?.rawValue, forKey: "general.language")
            L10n.current = language
            onLanguageChange?()
        }
    }
    var language: AppLanguage { languageChoice ?? AppLanguage.preferred() }
    @ObservationIgnored var onLanguageChange: (() -> Void)?
    /// Tela do Nimbo: `NimboDisplay.automatic`, `NimboDisplay.primary` ou o UUID de uma tela.
    var display: String {
        didSet {
            UserDefaults.standard.set(display, forKey: "general.display")
            NimboDisplay.choice = display
            onDisplayChange?()
        }
    }
    /// Telas conectadas, atualizadas quando o macOS muda a configuração de monitores.
    private(set) var connectedDisplays: [NimboDisplay.Option] = []
    @ObservationIgnored var onDisplayChange: (() -> Void)?
    private(set) var launchAtLoginStatus: SMAppService.Status = .notRegistered
    private(set) var launchAtLoginError: String?

    static let collapseChoices: [Double] = [0.25, 0.45, 0.8, 1.5]
    static let cycleIntervalChoices: [Double] = [3, 5, 10, 30]

    init() {
        let d = UserDefaults.standard
        hoverToExpand = d.object(forKey: "general.hoverToExpand") as? Bool ?? true
        let delay = d.double(forKey: "general.collapseDelay")
        collapseDelay = Self.collapseChoices.contains(delay) ? delay : 0.45
        hiddenTabs = Set(d.stringArray(forKey: "general.hiddenTabs") ?? [])
        tabOrder = d.stringArray(forKey: "general.tabOrder") ?? []
        startTab = d.string(forKey: "general.startTab") ?? ""
        overviewWidgets = OverviewGrid.decode(d.data(forKey: "overview.widgets.v1")) ?? OverviewGrid.defaultWidgets
        focusSound = d.object(forKey: "focus.sound") as? Bool ?? true
        showTagline = d.object(forKey: "general.showTagline") as? Bool ?? true
        collapsedDisplay = CollapsedDisplay(storage: d.string(forKey: "general.collapsedDisplay"))
        collapsedCycleItems = d.stringArray(forKey: "general.collapsedCycleItems")
            .map { Set($0.compactMap(CollapsedItem.init(rawValue:))) } ?? [.battery, .weather, .clock]
        let interval = d.double(forKey: "general.collapsedCycleInterval")
        collapsedCycleInterval = Self.cycleIntervalChoices.contains(interval) ? interval : 5
        languageChoice = d.string(forKey: "general.language").flatMap(AppLanguage.init(rawValue:))
        display = d.string(forKey: "general.display") ?? NimboDisplay.automatic
        L10n.current = languageChoice ?? AppLanguage.preferred()
        NimboDisplay.choice = display
        refreshDisplays()
        refreshLaunchAtLogin()
    }

    var launchAtLogin: Bool { launchAtLoginStatus == .enabled || launchAtLoginStatus == .requiresApproval }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = L10n.t("O macOS não aceitou o pedido. Instale o Nimbo na pasta Aplicativos e tente de novo.", "macOS didn't accept the request. Install Nimbo in the Applications folder and try again.")
        }
        refreshLaunchAtLogin()
    }

    func openLoginItemsSettings() { SMAppService.openSystemSettingsLoginItems() }

    func refreshDisplays() {
        let displays = NimboDisplay.connected
        if displays != connectedDisplays { connectedDisplays = displays }
    }

    func refreshLaunchAtLogin() { launchAtLoginStatus = SMAppService.mainApp.status }
}
