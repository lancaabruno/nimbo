import AppKit
import ApplicationServices
import NimboCore
import Observation

/// Avisos do sistema na notch: volume, brilho, Bluetooth, foco do macOS, espelhamento e
/// AirDrop. O que o Nimbo mostra deixa de aparecer na barra de menus do sistema.
@MainActor @Observable
final class SystemIndicators {
    var showVolume: Bool { didSet { save(showVolume, "volume"); apply() } }
    var showBrightness: Bool { didSet { save(showBrightness, "brightness"); apply() } }
    var showBluetooth: Bool { didSet { save(showBluetooth, "bluetooth"); apply() } }
    var showFocusMode: Bool { didSet { save(showFocusMode, "focusMode"); apply() } }
    var showMirroring: Bool { didSet { save(showMirroring, "mirroring"); apply() } }
    var showAirDrop: Bool { didSet { save(showAirDrop, "airDrop"); apply() } }

    let hud = SystemHUD()
    let airDrop = AirDropMonitor()
    private(set) var focusMode: FocusModeInfo?
    private(set) var isMirroring = false
    private(set) var announcement: SystemAnnouncement?
    private(set) var accessibilityGranted = AXIsProcessTrusted()
    private(set) var focusAccessGranted = true

    @ObservationIgnored private let bluetooth = BluetoothMonitor()
    @ObservationIgnored private let focus = FocusModeMonitor()
    @ObservationIgnored private let mirroring = MirroringMonitor()
    @ObservationIgnored private var announceTask: Task<Void, Never>?
    @ObservationIgnored private var permissionTimer: Timer?
    @ObservationIgnored private var permissionDeadline = Date.distantPast
    @ObservationIgnored private let accessibilityObserver = AccessibilityObserver()

    static let announceDuration: Double = 4

    init() {
        let d = UserDefaults.standard
        func pref(_ key: String) -> Bool { d.object(forKey: "indicators.\(key)") as? Bool ?? true }
        showVolume = pref("volume")
        showBrightness = pref("brightness")
        showBluetooth = pref("bluetooth")
        showFocusMode = pref("focusMode")
        showMirroring = pref("mirroring")
        showAirDrop = pref("airDrop")

        bluetooth.onAnnounce = { [weak self] in self?.announce($0) }
        focus.onChange = { [weak self] mode, announce in
            guard let self else { return }
            focusMode = mode
            guard announce else { return }
            if let mode {
                self.announce(.init(kind: .focusMode, symbol: mode.symbol, detail: mode.name,
                                    accessibilityLabel: L10n.t("\(mode.name) ativado", "\(mode.name) on")))
            } else {
                self.announce(.init(kind: .focusMode, symbol: "moon", detail: L10n.t("Foco desligado", "Focus off"),
                                    accessibilityLabel: L10n.t("Foco desligado", "Focus off")))
            }
        }
        mirroring.onChange = { [weak self] on in
            guard let self else { return }
            isMirroring = on
            announce(.init(kind: .mirroring, symbol: on ? "rectangle.on.rectangle" : "rectangle.on.rectangle.slash",
                           detail: on ? L10n.t("Espelhando", "Mirroring") : L10n.t("Espelhamento off", "Mirroring off"),
                           accessibilityLabel: on ? L10n.t("Espelhamento de tela ligado", "Screen mirroring on")
                                                  : L10n.t("Espelhamento de tela desligado", "Screen mirroring off")))
        }
        // Acessibilidade dada (ou tirada) direto nos Ajustes do Sistema, sem passar pelo botão
        // Permitir do Nimbo: o volume e o brilho passam a funcionar sem reabrir o app.
        accessibilityObserver.onChange = { [weak self] in self?.waitForPermissions() }
        apply()
    }

    private func save(_ value: Bool, _ key: String) {
        UserDefaults.standard.set(value, forKey: "indicators.\(key)")
    }

    /// Liga e desliga cada fonte e acerta a barra de menus do sistema.
    private func apply() {
        hud.handlesVolume = showVolume
        hud.handlesBrightness = showBrightness
        showBluetooth ? bluetooth.start() : bluetooth.stop()
        if showFocusMode { focus.start(); focusAccessGranted = focus.hasAccess } else { focus.stop(); focusMode = nil }
        if showMirroring { mirroring.start(); isMirroring = mirroring.isMirroring } else { mirroring.stop(); isMirroring = false }
        showAirDrop ? airDrop.start() : airDrop.stop()
        if let current = announcement, !isEnabled(current.kind) { announcement = nil }

        var managed = Set<ControlCenterItem>()
        if showVolume { managed.insert(.sound) }
        if showBrightness { managed.insert(.display) }
        if showFocusMode { managed.insert(.focusModes) }
        if showMirroring { managed.insert(.screenMirroring) }
        ControlCenterMenuBar.sync(managed: managed)
    }

    private func isEnabled(_ kind: NotchActivity.Kind) -> Bool {
        switch kind {
        case .bluetooth: showBluetooth
        case .focusMode: showFocusMode
        case .mirroring: showMirroring
        default: true
        }
    }

    private func announce(_ announcement: SystemAnnouncement) {
        guard isEnabled(announcement.kind) else { return }
        self.announcement = announcement
        announceTask?.cancel()
        announceTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.announceDuration))
            guard !Task.isCancelled else { return }
            self?.announcement = nil
        }
    }

    /// O que disputa o lugar ao lado da câmera: o volume/brilho na frente, depois o aviso.
    var activities: [NotchActivity] {
        [hud.activity, announcement?.activity].compactMap { $0 }
    }

    /// Símbolos fixos antes da bateria enquanto algo está ligado, como os itens da barra de
    /// menus que o Nimbo escondeu.
    var statusSymbols: [(symbol: String, label: String)] {
        var symbols: [(String, String)] = []
        if let focusMode { symbols.append((focusMode.symbol, focusMode.name)) }
        if isMirroring { symbols.append(("rectangle.on.rectangle", L10n.t("Espelhando a tela", "Mirroring the screen"))) }
        return symbols
    }

    // MARK: Permissões

    var needsAccessibility: Bool { showVolume || showBrightness || showAirDrop }

    func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
        waitForPermissions()
    }

    func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
        waitForPermissions()
    }

    func refreshPermissions() {
        let trusted = AXIsProcessTrusted()
        if trusted != accessibilityGranted {
            accessibilityGranted = trusted
            hud.updateTap()
            airDrop.retry()
        }
        if showFocusMode { focus.read(); focusAccessGranted = focus.hasAccess }
        let waiting = (needsAccessibility && !trusted) || (showFocusMode && !focus.hasAccess)
        if !waiting || Date() > permissionDeadline {
            permissionTimer?.invalidate()
            permissionTimer = nil
        }
    }

    /// Depois de pedir uma permissão, confere a cada 2 s por alguns minutos para ativar assim
    /// que for dada, sem precisar reabrir o Nimbo. Fora disso, confere ao abrir os Ajustes.
    private func waitForPermissions() {
        permissionDeadline = Date().addingTimeInterval(180)
        if permissionTimer == nil {
            let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshPermissions() }
            }
            timer.tolerance = 1
            RunLoop.main.add(timer, forMode: .common)
            permissionTimer = timer
        }
    }

    func stop() {
        announceTask?.cancel()
        permissionTimer?.invalidate()
        hud.stop()
        bluetooth.stop()
        focus.stop()
        mirroring.stop()
        airDrop.stop()
    }
}

/// Avisa quando a lista de apps com Acessibilidade muda. A confiança é atualizada um instante
/// depois do aviso, por isso quem ouve volta a conferir por alguns segundos.
@MainActor
private final class AccessibilityObserver: NSObject {
    var onChange: (() -> Void)?

    override init() {
        super.init()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(changed(_:)), name: Notification.Name("com.apple.accessibility.api"),
            object: nil, suspensionBehavior: .deliverImmediately)
    }

    @objc nonisolated private func changed(_ note: Notification) {
        MainActor.assumeIsolated { onChange?() }
    }
}
