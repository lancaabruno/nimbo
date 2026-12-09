import Foundation
import IOKit.ps
import IOKit.pwr_mgt
import Observation
import NimboCore

@MainActor @Observable
final class PowerMonitor {
    private(set) var percentage: Int?
    private(set) var isCharging = false
    private(set) var onACPower = false
    private(set) var keepingAwake = false
    private(set) var error: String?
    /// Acabou de entrar ou sair da tomada: a notch mostra a carga por alguns segundos.
    private(set) var isAnnouncingPower = false
    @ObservationIgnored private var source: CFRunLoopSource?
    @ObservationIgnored private var assertion = IOPMAssertionID(0)
    @ObservationIgnored private var announceTask: Task<Void, Never>?
    /// Nada a anunciar na primeira leitura: estar na tomada ao abrir o app não é novidade.
    @ObservationIgnored private var hasReadPower = false

    static let announceDuration: Double = 4

    init() {
        refresh()
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue().refresh()
            }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    /// Nível real da bateria; durante a carga a view acrescenta um raio ao lado,
    /// já que o SF Symbols só tem a variante com raio para a bateria cheia.
    var symbol: String {
        guard let percentage else { return "powerplug" }
        switch percentage {
        case 0..<15: return "battery.0percent"
        case 15..<40: return "battery.25percent"
        case 40..<65: return "battery.50percent"
        case 65..<90: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    var label: String { percentage.map { "\($0)%" } ?? L10n.t("Tomada", "Plugged in") }

    func refresh() {
        let wasOnACPower = onACPower
        defer { hasReadPower = true }
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { percentage = nil; return }
        for source in sources {
            guard let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = values[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = values[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            percentage = min(100, max(0, current * 100 / maximum))
            isCharging = values[kIOPSIsChargingKey] as? Bool ?? false
            onACPower = values[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            announcePowerChange(from: wasOnACPower)
            return
        }
        percentage = nil
        isCharging = false
        onACPower = true
        announcePowerChange(from: wasOnACPower)
    }

    /// Entrou ou saiu da tomada: avisa na notch e some sozinho, para a música voltar ao lugar.
    private func announcePowerChange(from wasOnACPower: Bool) {
        guard hasReadPower, wasOnACPower != onACPower else { return }
        isAnnouncingPower = true
        announceTask?.cancel()
        announceTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.announceDuration))
            guard !Task.isCancelled else { return }
            self?.isAnnouncingPower = false
        }
    }

    func toggleAwake() {
        error = nil
        if keepingAwake {
            releaseAssertion()
        } else {
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Nimbo: manter o Mac acordado" as CFString, &assertion
            )
            keepingAwake = result == kIOReturnSuccess
            if !keepingAwake { error = L10n.t("Não foi possível manter o Mac acordado.", "Couldn't keep the Mac awake.") }
        }
    }

    private func releaseAssertion() {
        if keepingAwake { IOPMAssertionRelease(assertion) }
        assertion = 0
        keepingAwake = false
    }

    func stop() {
        announceTask?.cancel()
        announceTask = nil
        isAnnouncingPower = false
        releaseAssertion()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
    }
}
