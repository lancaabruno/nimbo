import AppKit
import CoreGraphics
import IOBluetooth
import NimboCore
import Observation

/// Um aviso curto na notch (conectou, ligou, desligou) que some sozinho.
struct SystemAnnouncement: Equatable {
    let kind: NotchActivity.Kind
    let symbol: String
    let detail: String
    let accessibilityLabel: String

    var activity: NotchActivity {
        NotchActivity(kind: kind, priority: .liveActivity, symbol: symbol, detail: detail,
                      accessibilityLabel: accessibilityLabel)
    }
}

// MARK: - Bluetooth

/// Dispositivos Bluetooth conectando e desconectando, com a carga quando o macOS informa.
@MainActor
final class BluetoothMonitor: NSObject {
    var onAnnounce: ((SystemAnnouncement) -> Void)?
    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotifications: [String: IOBluetoothUserNotification] = [:]
    /// O macOS avisa na hora os que já estavam conectados; isso não é novidade.
    private var startedAt = Date.distantFuture

    func start() {
        guard connectNotification == nil else { return }
        startedAt = Date()
        connectNotification = IOBluetoothDevice.register(forConnectNotifications: self,
                                                         selector: #selector(connected(_:device:)))
    }

    func stop() {
        connectNotification?.unregister()
        connectNotification = nil
        disconnectNotifications.values.forEach { $0.unregister() }
        disconnectNotifications = [:]
    }

    /// O IOBluetooth chama numa thread própria; o trabalho segue na main.
    @objc nonisolated private func connected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        nonisolated(unsafe) let device = device
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.handleConnect(device) }
        }
    }

    private func handleConnect(_ device: IOBluetoothDevice) {
        do {
            let address = device.addressString ?? UUID().uuidString
            disconnectNotifications[address]?.unregister()
            disconnectNotifications[address] = device.register(forDisconnectNotification: self,
                                                               selector: #selector(disconnected(_:device:)))
            guard Date().timeIntervalSince(startedAt) > 3 else { return }
            let name = device.name ?? L10n.t("Dispositivo", "Device")
            let symbol = Self.symbol(for: device)
            announce(name: name, symbol: symbol, battery: nil, connected: true)
            // A carga chega um pouco depois da conexão; o system_profiler é lento, fora da main.
            guard let address = device.addressString else { return }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2.5))
                let level = await Task.detached { Self.batteryLevel(address: address) }.value
                if let level { self?.announce(name: name, symbol: symbol, battery: level, connected: true) }
            }
        }
    }

    @objc nonisolated private func disconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        nonisolated(unsafe) let device = device
        nonisolated(unsafe) let notification = notification
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.handleDisconnect(notification, device) }
        }
    }

    private func handleDisconnect(_ notification: IOBluetoothUserNotification, _ device: IOBluetoothDevice) {
        do {
            notification.unregister()
            if let address = device.addressString { disconnectNotifications[address] = nil }
            announce(name: device.name ?? L10n.t("Dispositivo", "Device"), symbol: Self.symbol(for: device),
                     battery: nil, connected: false)
        }
    }

    private func announce(name: String, symbol: String, battery: Int?, connected: Bool) {
        let short = name.count > 16 ? String(name.prefix(15)) + "…" : name
        let detail = battery.map { "\(short) · \($0)%" } ?? short
        let state = connected ? L10n.t("conectado", "connected") : L10n.t("desconectado", "disconnected")
        onAnnounce?(SystemAnnouncement(
            kind: .bluetooth, symbol: connected ? symbol : "\(symbol.replacingOccurrences(of: ".fill", with: ""))",
            detail: connected ? detail : L10n.t("\(short) saiu", "\(short) left"),
            accessibilityLabel: "\(name) \(state)" + (battery.map { ", \($0)%" } ?? "")))
    }

    private static func symbol(for device: IOBluetoothDevice) -> String {
        let name = (device.name ?? "").lowercased()
        if name.contains("airpods max") { return "airpodsmax" }
        if name.contains("airpods pro") { return "airpodspro" }
        if name.contains("airpods") { return "airpods" }
        switch device.deviceClassMajor {
        case 0x04: return "headphones"
        case 0x02: return "iphone"
        case 0x05:
            let minor = device.deviceClassMinor
            if minor & 0x10 != 0 { return "keyboard.fill" }
            if minor & 0x20 != 0 { return "computermouse.fill" }
            return "gamecontroller.fill"
        default: return "dot.radiowaves.left.and.right"
        }
    }

    nonisolated private static func batteryLevel(address: String) -> Int? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json", "-detailLevel", "basic"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return BluetoothBattery.level(in: data, address: address)
    }
}

// MARK: - Foco do macOS

/// Lê o modo de foco ativo dos arquivos do macOS. A pasta é protegida: precisa do Acesso
/// Total ao Disco. Observa a pasta (sem custo em repouso) e confere a cada 30 s como reserva.
@MainActor
final class FocusModeMonitor {
    var onChange: ((FocusModeInfo?, _ announce: Bool) -> Void)?
    private(set) var mode: FocusModeInfo?
    private(set) var hasAccess = true
    private var source: DispatchSourceFileSystemObject?
    private var timer: Timer?
    private var hasRead = false

    private static let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/DoNotDisturb/DB")

    func start() {
        guard timer == nil else { return }
        read()
        watch()
        let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.read(); if self?.source == nil { self?.watch() } }
        }
        timer.tolerance = 10
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        source?.cancel()
        source = nil
        hasRead = false
    }

    private func watch() {
        guard source == nil else { return }
        let fd = open(Self.folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete, .attrib],
                                                               queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                // O macOS grava em etapas; espera um instante para ler o arquivo completo.
                _ = Task { try? await Task.sleep(for: .milliseconds(250)); self?.read() }
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        self.source = source
    }

    func read() {
        let assertions = try? Data(contentsOf: Self.folder.appending(path: "Assertions.json"))
        hasAccess = assertions != nil || FileManager.default.isReadableFile(atPath: Self.folder.path)
        let configurations = try? Data(contentsOf: Self.folder.appending(path: "ModeConfigurations.json"))
        let next = assertions.flatMap { FocusModeInfo.active(assertions: $0, configurations: configurations) }
        let announce = hasRead
        hasRead = true
        guard next != mode else { return }
        mode = next
        onChange?(next, announce)
    }
}

// MARK: - Espelhamento de tela

/// Espelhamento (AirPlay ou cabo) ligado: alguma tela está num conjunto espelhado.
@MainActor
final class MirroringMonitor {
    var onChange: ((Bool) -> Void)?
    private(set) var isMirroring = false
    private var registered = false

    func start() {
        guard !registered else { return }
        registered = true
        isMirroring = Self.check()
        CGDisplayRegisterReconfigurationCallback(Self.callback, Unmanaged.passUnretained(self).toOpaque())
    }

    func stop() {
        guard registered else { return }
        CGDisplayRemoveReconfigurationCallback(Self.callback, Unmanaged.passUnretained(self).toOpaque())
        registered = false
    }

    private static let callback: CGDisplayReconfigurationCallBack = { _, flags, refcon in
        guard let refcon, !flags.contains(.beginConfigurationFlag) else { return }
        let monitor = Unmanaged<MirroringMonitor>.fromOpaque(refcon).takeUnretainedValue()
        DispatchQueue.main.async { MainActor.assumeIsolated { monitor.refresh() } }
    }

    private func refresh() {
        let now = Self.check()
        guard now != isMirroring else { return }
        isMirroring = now
        onChange?(now)
    }

    private static func check() -> Bool {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return ids.contains { CGDisplayIsInMirrorSet($0) != 0 }
    }
}

// MARK: - Itens do Centro de Controle

/// Esconde da barra de menus os itens que o Nimbo passa a mostrar e devolve o valor anterior
/// quando o Nimbo deixa de cuidar deles.
@MainActor
enum ControlCenterMenuBar {
    private static let domain = "com.apple.controlcenter" as CFString
    private static let originalsKey = "indicators.menuBarOriginals"

    static func sync(managed: Set<ControlCenterItem>) {
        let defaults = UserDefaults.standard
        // Guarda -1 para "a chave não existia".
        var originals = defaults.dictionary(forKey: originalsKey) as? [String: Int] ?? [:]
        var changed = false
        for item in ControlCenterItem.allCases {
            let current = read(item)
            let original: Int?? = originals[item.rawValue].map { saved -> Int? in saved == -1 ? nil : saved }
            switch ControlCenterItem.plan(managed: managed.contains(item), current: current, original: original) {
            case .none: break
            case .remember(let value):
                originals[item.rawValue] = value ?? -1
            case .hide(let remembered):
                if let remembered { originals[item.rawValue] = remembered ?? -1 }
                write(item, ControlCenterItem.hiddenValue)
                changed = true
            case .restore(let value):
                write(item, value)
                originals[item.rawValue] = nil
                changed = true
            case .forget:
                originals[item.rawValue] = nil
            }
        }
        defaults.set(originals, forKey: originalsKey)
        guard changed else { return }
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
        // O Centro de Controle só relê os itens ao reiniciar; o launchd o abre de novo na hora.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        process.arguments = ["ControlCenter"]
        try? process.run()
    }

    private static func read(_ item: ControlCenterItem) -> Int? {
        CFPreferencesCopyValue(item.rawValue as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) as? Int
    }

    private static func write(_ item: ControlCenterItem, _ value: Int?) {
        CFPreferencesSetValue(item.rawValue as CFString, value.map { $0 as CFNumber }, domain,
                              kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    }
}
