import AppKit
import CoreAudio

// Dependências externas do MixerModel. Em produção falam com o Core Audio e o macOS;
// nos testes são substituídas por versões falsas.

/// Um app interceptado (tap + aggregate device + IOProc).
protocol AudioTapping: AnyObject {
    var processObjectIDs: [AudioObjectID] { get }
    var outputDeviceID: AudioDeviceID { get }
    var targetGain: Float { get set }
    var outputPeaks: (left: Float, right: Float) { get }
    /// Troca os processos interceptados sem recriar o tap. Lança se não for possível.
    func updateProcesses(_ ids: [AudioObjectID]) throws
    /// IOProc parado enquanto o app não toca (o app fica mudo, não em 100%).
    var isSuspended: Bool { get }
    func setSuspended(_ suspended: Bool)
    func stop()
}

/// Dispositivo de saída padrão e seu volume geral.
protocol OutputDeviceControlling: AnyObject {
    var onDeviceChange: ((AudioDeviceID) -> Void)? { get set }
    var onVolumeChange: ((Float, Bool) -> Void)? { get set }
    var deviceID: AudioDeviceID { get }
    var deviceName: String { get }
    var hasVolumeControl: Bool { get }
    var onDevicesChange: (() -> Void)? { get set }
    var outputDevices: [OutputDeviceInfo] { get }
    func start()
    func setVolume(_ value: Float)
    func setMuted(_ muted: Bool)
    func setDefaultDevice(_ id: AudioDeviceID) throws
}

/// Fonte da lista de apps com áudio.
protocol AudioAppSource: AnyObject {
    var onChange: (([AudioApp]) -> Void)? { get set }
    func start()
    /// Intervalo da checagem de "está tocando / usando o microfone"; `nil` desliga
    /// (mudanças na lista de processos e no "tocando / microfone" de cada processo continuam
    /// chegando pelos listeners do Core Audio).
    func setPollInterval(_ seconds: TimeInterval?)
}

/// Agenda trabalho para depois (o atraso antes de desfazer um tap em 100%).
protocol DelayedScheduler {
    func schedule(after seconds: TimeInterval, _ work: DispatchWorkItem)
}

struct MixerEnvironment {
    var output: OutputDeviceControlling
    var appSource: AudioAppSource
    /// `suspended`: o tap nasce parado (app em silêncio), sem ligar o dispositivo de saída.
    var makeTap: (
        _ processObjectIDs: [AudioObjectID], _ outputDeviceID: AudioDeviceID, _ gain: Float, _ suspended: Bool
    ) throws -> AudioTapping
    var scheduler: DelayedScheduler
    var defaults: UserDefaults
    var permission: AudioCapturePermission

    static func live() -> MixerEnvironment {
        MixerEnvironment(
            output: OutputDeviceMonitor(),
            appSource: AudioProcessMonitor(),
            makeTap: { ids, device, gain, suspended in
                try ProcessTap(processObjectIDs: ids, outputDeviceID: device, gain: gain, suspended: suspended)
            },
            scheduler: MainQueueScheduler(),
            defaults: .standard,
            permission: TCCAudioCapturePermission()
        )
    }
}

// MARK: - Implementações reais

extension ProcessTap: AudioTapping {}
extension OutputDeviceMonitor: OutputDeviceControlling {}
extension AudioProcessMonitor: AudioAppSource {}

struct MainQueueScheduler: DelayedScheduler {
    func schedule(after seconds: TimeInterval, _ work: DispatchWorkItem) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}
