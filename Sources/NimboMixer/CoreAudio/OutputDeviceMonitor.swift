import AudioToolbox
import CoreAudio
import Foundation

/// Uma saída que o usuário pode escolher no popover.
struct OutputDeviceInfo: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
    let uid: String

    /// Dados brutos de um dispositivo, para decidir se ele entra na lista.
    struct Candidate {
        let id: AudioDeviceID
        let name: String
        let uid: String?
        let outputChannels: Int
        let canBeDefault: Bool
    }

    /// Prefixo dos aggregate devices que o próprio Nimbo cria (um por app interceptado).
    static let ownAggregatePrefix = "com.lancaabruno.nimbo.mixer."

    /// Só saídas de verdade, que podem ser a padrão, sem os aggregates do próprio app; por nome.
    static func selectable(_ candidates: [Candidate]) -> [OutputDeviceInfo] {
        candidates
            .filter { $0.outputChannels > 0 && $0.canBeDefault }
            .compactMap { c in
                guard let uid = c.uid, !uid.hasPrefix(ownAggregatePrefix) else { return nil }
                return OutputDeviceInfo(id: c.id, name: c.name, uid: uid)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

/// Observa o dispositivo de saída padrão e controla seu volume geral.
final class OutputDeviceMonitor {
    var onDeviceChange: ((AudioDeviceID) -> Void)?
    var onVolumeChange: ((Float, Bool) -> Void)?
    /// A lista de dispositivos mudou (ex.: AirPods conectados).
    var onDevicesChange: (() -> Void)?
    private var devicesListener: AudioObjectPropertyListenerBlock?

    private(set) var deviceID = AudioDeviceID(kAudioObjectUnknown)
    private var defaultListener: AudioObjectPropertyListenerBlock?
    private var volumeListener: AudioObjectPropertyListenerBlock?

    private static let volumeAddress = AudioObjectPropertyAddress(
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioDevicePropertyScopeOutput
    )
    private static let muteAddress = AudioObjectPropertyAddress(
        kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput
    )

    func start() {
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.updateDevice() }
        defaultListener = block
        var address = AudioObjectPropertyAddress(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(.system, &address, .main, block)

        let devicesBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.onDevicesChange?() }
        devicesListener = devicesBlock
        var devicesAddress = AudioObjectPropertyAddress(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(.system, &devicesAddress, .main, devicesBlock)

        updateDevice()
    }

    var outputDevices: [OutputDeviceInfo] { AudioDevices.outputDevices() }

    /// Troca a saída padrão do sistema (como em Ajustes › Som).
    func setDefaultDevice(_ id: AudioDeviceID) throws {
        try AudioObjectID.system.write(AudioObjectPropertyAddress(kAudioHardwarePropertyDefaultOutputDevice), value: id)
    }

    private func updateDevice() {
        let newID = (try? AudioDevices.defaultOutputDevice()) ?? AudioDeviceID(kAudioObjectUnknown)
        guard newID != deviceID else { return }
        removeVolumeListener()
        deviceID = newID
        addVolumeListener()
        onDeviceChange?(newID)
        notifyVolume()
    }

    private func addVolumeListener() {
        guard deviceID != kAudioObjectUnknown else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.notifyVolume() }
        volumeListener = block
        for address in [Self.volumeAddress, Self.muteAddress] where deviceID.hasProperty(address) {
            var address = address
            AudioObjectAddPropertyListenerBlock(deviceID, &address, .main, block)
        }
    }

    private func removeVolumeListener() {
        guard let block = volumeListener, deviceID != kAudioObjectUnknown else { return }
        for address in [Self.volumeAddress, Self.muteAddress] where deviceID.hasProperty(address) {
            var address = address
            AudioObjectRemovePropertyListenerBlock(deviceID, &address, .main, block)
        }
        volumeListener = nil
    }

    private func notifyVolume() {
        onVolumeChange?(volume ?? 1, isMuted)
    }

    var deviceName: String { AudioDevices.name(of: deviceID) }

    var hasVolumeControl: Bool { deviceID.isPropertySettable(Self.volumeAddress) }

    var volume: Float? {
        try? deviceID.read(Self.volumeAddress, default: Float32(0))
    }

    func setVolume(_ value: Float) {
        try? deviceID.write(Self.volumeAddress, value: Float32(max(0, min(value, 1))))
    }

    var isMuted: Bool {
        ((try? deviceID.read(Self.muteAddress, default: UInt32(0))) ?? 0) != 0
    }

    func setMuted(_ muted: Bool) {
        try? deviceID.write(Self.muteAddress, value: UInt32(muted ? 1 : 0))
    }
}
