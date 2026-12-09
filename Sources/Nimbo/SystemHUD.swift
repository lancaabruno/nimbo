import AppKit
import AudioToolbox
import CoreAudio
import NimboCore
import Observation

/// Volume e brilho na notch no lugar do aviso do macOS. Com a permissão de Acessibilidade,
/// o Nimbo recebe as teclas de mídia antes do sistema, aplica a mudança e não deixa o aviso
/// do macOS aparecer. Sem ela, só acompanha o volume (o aviso do sistema aparece junto).
@MainActor @Observable
final class SystemHUD {
    enum Kind { case volume, brightness }
    struct Reading: Equatable {
        let kind: Kind
        let level: Double
        let muted: Bool
    }

    /// O que a notch mostra agora; some sozinho depois de um instante.
    private(set) var reading: Reading?
    private(set) var tapActive = false

    var handlesVolume = false { didSet { updateTap(); if handlesVolume != oldValue { volume.isListening = handlesVolume } } }
    var handlesBrightness = false { didSet { updateTap() } }

    @ObservationIgnored private let volume = SystemVolume()
    @ObservationIgnored private let brightness = BuiltInBrightness()
    @ObservationIgnored private var hideTask: Task<Void, Never>?
    @ObservationIgnored private var tap: CFMachPort?
    @ObservationIgnored private var tapSource: CFRunLoopSource?

    static let visibleDuration: Double = 1.6

    init() {
        // Mudanças vindas de fora (Centro de Controle, fones, aba Volume) também aparecem.
        volume.onChange = { [weak self] level, muted in self?.show(.init(kind: .volume, level: level, muted: muted)) }
    }

    var activity: NotchActivity? {
        guard let reading else { return nil }
        switch reading.kind {
        case .volume:
            let percent = Int((reading.level * 100).rounded())
            return NotchActivity(kind: .volume, priority: .systemIndicator,
                                 symbol: LevelStep.speakerSymbol(level: reading.level, muted: reading.muted),
                                 level: reading.muted ? 0 : reading.level,
                                 accessibilityLabel: reading.muted ? L10n.t("Som silenciado", "Sound muted")
                                    : L10n.t("Volume \(percent)%", "Volume \(percent)%"))
        case .brightness:
            let percent = Int((reading.level * 100).rounded())
            return NotchActivity(kind: .brightness, priority: .systemIndicator,
                                 symbol: reading.level < 0.5 ? "sun.min.fill" : "sun.max.fill",
                                 level: reading.level,
                                 accessibilityLabel: L10n.t("Brilho \(percent)%", "Brightness \(percent)%"))
        }
    }

    private func show(_ reading: Reading) {
        self.reading = reading
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.visibleDuration))
            guard !Task.isCancelled else { return }
            self?.reading = nil
        }
    }

    // MARK: Teclas

    /// Liga ou desliga o tap conforme as opções e a permissão. Chamado também quando a
    /// permissão de Acessibilidade pode ter mudado.
    func updateTap() {
        let wanted = (handlesVolume || handlesBrightness) && AXIsProcessTrusted()
        if wanted, tap == nil { installTap() }
        if !wanted, tap != nil { removeTap() }
        tapActive = tap != nil
    }

    private func installTap() {
        let mask = CGEventMask(1) << 14 // NX_SYSDEFINED: teclas de mídia
        // Devolver `nil` engole a tecla: o macOS não mostra o aviso dele.
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let hud = Unmanaged<SystemHUD>.fromOpaque(refcon).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                MainActor.assumeIsolated { hud.reenableTap() }
                return Unmanaged.passUnretained(event)
            }
            guard type.rawValue == 14, let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8 else {
                return Unmanaged.passUnretained(event)
            }
            let data = ns.data1
            let fine = ns.modifierFlags.contains([.option, .shift])
            let consumed = MainActor.assumeIsolated { hud.handleKey(data: data, fine: fine) }
            return consumed ? nil : Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        tapSource = source
    }

    private func removeTap() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tap = nil
        tapSource = nil
    }

    private func reenableTap() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }

    /// `true` quando o Nimbo cuidou da tecla (de descer e de subir, para o sistema não ver nenhuma).
    private func handleKey(data: Int, fine: Bool) -> Bool {
        let key = (data & 0xFFFF_0000) >> 16
        let isDown = ((data & 0xFF00) >> 8) == 0xA
        let handled: Bool
        switch key {
        case 0, 1: handled = handlesVolume && (!isDown || stepVolume(up: key == 0, fine: fine))
        case 7: handled = handlesVolume && (!isDown || toggleMute())
        case 2, 3: handled = handlesBrightness && (!isDown || stepBrightness(up: key == 2, fine: fine))
        default: handled = false
        }
        return handled
    }

    /// `false` quando a saída não tem volume (HDMI, por exemplo): o macOS mostra o aviso dele.
    private func stepVolume(up: Bool, fine: Bool) -> Bool {
        guard let current = volume.level else { return false }
        if volume.isMuted && up { volume.setMuted(false) }
        let next = LevelStep.next(from: current, up: up, fine: fine)
        volume.setLevel(next)
        if next == 0 { volume.setMuted(true) } else if volume.isMuted { volume.setMuted(false) }
        show(.init(kind: .volume, level: next, muted: volume.isMuted))
        return true
    }

    private func toggleMute() -> Bool {
        guard let level = volume.level else { return false }
        volume.setMuted(!volume.isMuted)
        show(.init(kind: .volume, level: level, muted: volume.isMuted))
        return true
    }

    /// `false` sem tela embutida (só monitores externos): deixa a tecla para o sistema.
    private func stepBrightness(up: Bool, fine: Bool) -> Bool {
        guard let current = brightness.level else { return false }
        let next = LevelStep.next(from: current, up: up, fine: fine)
        guard brightness.setLevel(next) else { return false }
        show(.init(kind: .brightness, level: next, muted: false))
        return true
    }

    func stop() {
        hideTask?.cancel()
        removeTap()
        volume.isListening = false
    }
}

// MARK: - Volume da saída padrão

/// Volume geral da saída padrão pelo Core Audio. Observa a troca de saída e o volume dela.
@MainActor
final class SystemVolume {
    var onChange: ((Double, Bool) -> Void)?
    var isListening = false { didSet { isListening ? start() : stop() } }

    private var device = AudioDeviceID(kAudioObjectUnknown)
    private var last: (device: AudioDeviceID, level: Double, muted: Bool)?
    private var defaultBlock: AudioObjectPropertyListenerBlock?
    private var volumeBlock: AudioObjectPropertyListenerBlock?

    private static var defaultAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)
    private static var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume, mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)
    private static var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)

    var level: Double? {
        refreshDevice()
        guard device != kAudioObjectUnknown, AudioObjectHasProperty(device, &Self.volumeAddress) else { return nil }
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &Self.volumeAddress, &settable) == noErr, settable.boolValue else { return nil }
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(device, &Self.volumeAddress, 0, nil, &size, &value) == noErr else { return nil }
        return Double(value)
    }

    func setLevel(_ value: Double) {
        var value = Float32(min(1, max(0, value)))
        AudioObjectSetPropertyData(device, &Self.volumeAddress, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    var isMuted: Bool {
        guard AudioObjectHasProperty(device, &Self.muteAddress) else { return false }
        var value = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(device, &Self.muteAddress, 0, nil, &size, &value)
        return value != 0
    }

    func setMuted(_ muted: Bool) {
        guard AudioObjectHasProperty(device, &Self.muteAddress) else { return }
        var value = UInt32(muted ? 1 : 0)
        AudioObjectSetPropertyData(device, &Self.muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private func refreshDevice() {
        var id = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &Self.defaultAddress, 0, nil, &size, &id)
        guard id != device else { return }
        removeVolumeListener()
        device = id
        if isListening { addVolumeListener() }
    }

    private func start() {
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { _ = self?.level; self?.record(announce: false) }
        }
        defaultBlock = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &Self.defaultAddress, .main, block)
        refreshDevice()
        addVolumeListener()
        record(announce: false)
    }

    private func stop() {
        if let defaultBlock {
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &Self.defaultAddress, .main, defaultBlock)
        }
        defaultBlock = nil
        removeVolumeListener()
        last = nil
    }

    private func addVolumeListener() {
        guard device != kAudioObjectUnknown, volumeBlock == nil else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.record(announce: true) }
        }
        volumeBlock = block
        for address in [Self.volumeAddress, Self.muteAddress] {
            var address = address
            if AudioObjectHasProperty(device, &address) {
                AudioObjectAddPropertyListenerBlock(device, &address, .main, block)
            }
        }
    }

    private func removeVolumeListener() {
        guard let volumeBlock, device != kAudioObjectUnknown else { self.volumeBlock = nil; return }
        for address in [Self.volumeAddress, Self.muteAddress] {
            var address = address
            AudioObjectRemovePropertyListenerBlock(device, &address, .main, volumeBlock)
        }
        self.volumeBlock = nil
    }

    /// Avisa só quando o volume da mesma saída muda; trocar de saída não é "mudar o volume".
    private func record(announce: Bool) {
        guard let level else { last = nil; return }
        let muted = isMuted
        defer { last = (device, level, muted) }
        guard announce, let last, last.device == device,
              abs(last.level - level) > 0.001 || last.muted != muted else { return }
        onChange?(level, muted)
    }
}

// MARK: - Brilho da tela embutida

/// Brilho da tela do MacBook pelo DisplayServices, o mesmo framework privado que apps como o
/// MonitorControl usam (não há API pública para isso). Sem tela embutida, fica indisponível.
@MainActor
final class BuiltInBrightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private let get: Get?
    private let set: Set?

    init() {
        let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
        get = handle.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: Get.self) }
        set = handle.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: Set.self) }
    }

    private var display: CGDirectDisplayID? {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        return ids.first { CGDisplayIsBuiltin($0) != 0 }
    }

    var level: Double? {
        guard let get, let display else { return nil }
        var value: Float = 0
        return get(display, &value) == 0 ? Double(value) : nil
    }

    func setLevel(_ value: Double) -> Bool {
        guard let set, let display else { return false }
        return set(display, Float(min(1, max(0, value)))) == 0
    }
}
