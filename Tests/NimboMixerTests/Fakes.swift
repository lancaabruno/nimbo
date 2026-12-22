import AppKit
import CoreAudio
@testable import NimboMixer

struct FakeError: Error, CustomStringConvertible {
    var description: String { "AudioHardwareCreateProcessTap falhou ('!obj')" }
}

final class FakeTap: AudioTapping {
    private(set) var processObjectIDs: [AudioObjectID]
    let outputDeviceID: AudioDeviceID
    var targetGain: Float
    var outputPeaks: (left: Float, right: Float) = (0, 0)
    private(set) var stopCount = 0
    var isStopped: Bool { stopCount > 0 }
    var updateFails = false
    private(set) var updates: [[AudioObjectID]] = []

    init(processObjectIDs: [AudioObjectID], outputDeviceID: AudioDeviceID, gain: Float, suspended: Bool = false) {
        self.processObjectIDs = processObjectIDs
        self.outputDeviceID = outputDeviceID
        self.targetGain = gain
        isSuspended = suspended
        startedSuspended = suspended
    }

    func stop() { stopCount += 1 }

    let startedSuspended: Bool
    private(set) var isSuspended = false
    private(set) var suspendCount = 0
    func setSuspended(_ suspended: Bool) {
        if suspended && !isSuspended { suspendCount += 1 }
        isSuspended = suspended
    }

    func updateProcesses(_ ids: [AudioObjectID]) throws {
        updates.append(ids)
        if updateFails { throw FakeError() }
        processObjectIDs = ids
    }
}

/// Cria taps falsos e registra cada criação; pode ser configurada para falhar.
final class FakeTapFactory {
    private(set) var created: [FakeTap] = []
    var shouldFail = false
    /// Taps novos já nascem sem conseguir trocar processos no lugar.
    var updatesFail = false
    /// Roda antes de cada criação (para o teste ver o estado no momento da troca).
    var beforeMake: (() -> Void)?

    func make(_ ids: [AudioObjectID], _ device: AudioDeviceID, _ gain: Float, _ suspended: Bool) throws -> AudioTapping {
        beforeMake?()
        if shouldFail { throw FakeError() }
        let tap = FakeTap(processObjectIDs: ids, outputDeviceID: device, gain: gain, suspended: suspended)
        tap.updateFails = updatesFail
        created.append(tap)
        return tap
    }
}

final class FakeOutput: OutputDeviceControlling {
    var onDeviceChange: ((AudioDeviceID) -> Void)?
    var onVolumeChange: ((Float, Bool) -> Void)?
    var onDevicesChange: (() -> Void)?
    var outputDevices: [OutputDeviceInfo] = [
        OutputDeviceInfo(id: 50, name: "Alto-falantes do MacBook", uid: "BuiltInSpeakerDevice"),
    ]
    var setDefaultFails = false
    private(set) var defaultWrites: [AudioDeviceID] = []
    var deviceID: AudioDeviceID = 50
    var deviceName = "Alto-falantes do MacBook"
    var hasVolumeControl = true
    var volume: Float = 0.5
    var muted = false
    private(set) var volumeWrites: [Float] = []
    private(set) var muteWrites: [Bool] = []

    func start() {
        onDeviceChange?(deviceID)
        onVolumeChange?(volume, muted)
    }

    func setDefaultDevice(_ id: AudioDeviceID) throws {
        defaultWrites.append(id)
        if setDefaultFails { throw FakeError() }
        // O sistema avisa a troca como faria o listener real.
        let name = outputDevices.first { $0.id == id }?.name ?? "Saída"
        switchTo(id, name: name)
    }

    /// Simula um dispositivo conectado ou desconectado.
    func devicesChanged(_ devices: [OutputDeviceInfo]) {
        outputDevices = devices
        onDevicesChange?()
    }

    func setVolume(_ value: Float) { volumeWrites.append(value); volume = value }
    func setMuted(_ muted: Bool) { muteWrites.append(muted); self.muted = muted }

    /// Simula a troca da saída padrão (ex.: conectar AirPods).
    func switchTo(_ id: AudioDeviceID, name: String, hasVolume: Bool = true) {
        deviceID = id
        deviceName = name
        hasVolumeControl = hasVolume
        onDeviceChange?(id)
        onVolumeChange?(volume, muted)
    }

    /// Simula alguém mudando o volume pelo teclado / Central de Controle.
    func externalVolumeChange(_ volume: Float, muted: Bool) {
        self.volume = volume
        self.muted = muted
        onVolumeChange?(volume, muted)
    }
}

final class FakeAppSource: AudioAppSource {
    var onChange: (([AudioApp]) -> Void)?
    private(set) var started = false
    func start() { started = true }
    private(set) var pollInterval: TimeInterval?
    func setPollInterval(_ seconds: TimeInterval?) { pollInterval = seconds }
    func send(_ apps: [AudioApp]) { onChange?(apps) }
}

final class FakePermission: AudioCapturePermission {
    var current: PermissionStatus = .authorized
    private(set) var requestCount = 0
    private(set) var openedSettings = 0
    private var pending: [(Bool) -> Void] = []

    func status() -> PermissionStatus { current }

    func request(_ completion: @escaping (Bool) -> Void) {
        requestCount += 1
        pending.append(completion)
    }

    func openSystemSettings() { openedSettings += 1 }

    /// O usuário responde ao pedido do sistema.
    func answer(_ granted: Bool) {
        current = granted ? .authorized : .denied
        let callbacks = pending
        pending.removeAll()
        callbacks.forEach { $0(granted) }
    }
}

/// Guarda o trabalho agendado para o teste decidir quando roda.
final class FakeScheduler: DelayedScheduler {
    private(set) var scheduled: [(delay: TimeInterval, work: DispatchWorkItem)] = []

    func schedule(after seconds: TimeInterval, _ work: DispatchWorkItem) {
        scheduled.append((seconds, work))
    }

    var pending: Int { scheduled.filter { !$0.work.isCancelled }.count }

    func runAll() {
        let items = scheduled
        scheduled.removeAll()
        for item in items where !item.work.isCancelled { item.work.perform() }
    }
}

/// Model com todas as dependências falsas.
@MainActor
final class Harness {
    let output = FakeOutput()
    let source = FakeAppSource()
    let taps = FakeTapFactory()
    let scheduler = FakeScheduler()
    let permission = FakePermission()
    /// Pasta temporária própria: um nome de suíte comum deixaria um .plist vazio em
    /// ~/Library/Preferences a cada teste, mesmo com `removePersistentDomain`. Com um caminho
    /// absoluto o cfprefsd grava ali, e o `deinit` apaga a pasta.
    let folder: URL
    let suiteName: String
    let defaults: UserDefaults
    private(set) var model: MixerModel!

    init(savedSettings: [String: AppSetting]? = nil, rawSettings: Data? = nil, configure: (Harness) -> Void = { _ in }) {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("NimboMixerTests-\(UUID().uuidString)")
        suiteName = folder.appendingPathComponent("defaults").path
        defaults = UserDefaults(suiteName: suiteName)!
        if let savedSettings {
            defaults.set(try! JSONEncoder().encode(savedSettings), forKey: MixerModel.defaultsKey)
        }
        if let rawSettings { defaults.set(rawSettings, forKey: MixerModel.defaultsKey) }
        configure(self)
        let taps = self.taps
        model = MixerModel(environment: MixerEnvironment(
            output: output,
            appSource: source,
            makeTap: { try taps.make($0, $1, $2, $3) },
            scheduler: scheduler,
            defaults: defaults,
            permission: permission
        ))
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Configurações gravadas no UserDefaults (o que sobrevive a reiniciar o app).
    var persisted: [String: AppSetting] {
        guard let data = defaults.data(forKey: MixerModel.defaultsKey) else { return [:] }
        return (try? JSONDecoder().decode([String: AppSetting].self, from: data)) ?? [:]
    }

    /// Tap ativo de um app (o do model), como FakeTap.
    func tap(_ id: String) -> FakeTap? { model.taps[id] as? FakeTap }
}

func app(
    _ id: String, _ name: String? = nil, playing: Bool = false, mic: Bool = false,
    regular: Bool = true, ids: [AudioObjectID]? = nil
) -> AudioApp {
    AudioApp(
        id: id, name: name ?? id, appPID: getpid(),
        processObjectIDs: ids ?? [AudioObjectID(abs(id.hashValue % 10_000) + 100)],
        isPlaying: playing, isRegularApp: regular, isUsingMic: mic
    )
}
