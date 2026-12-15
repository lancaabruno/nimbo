import AppKit
import CoreAudio
import Darwin

/// Um processo que o Core Audio conhece (qualquer processo que já abriu áudio).
struct AudioProcess: Hashable {
    let objectID: AudioObjectID
    let pid: pid_t
    let bundleID: String
    let isRunningOutput: Bool
    let isRunningInput: Bool
}

/// Um aplicativo "visível" que agrupa um ou mais processos de áudio
/// (ex.: o Chrome toca som pelos seus "Helper", o Safari pelo WebContent).
struct AudioApp: Identifiable, Hashable {
    /// Chave estável: bundle ID do app responsável (ou "pid:<n>").
    let id: String
    let name: String
    let appPID: pid_t
    let processObjectIDs: [AudioObjectID]
    let isPlaying: Bool
    /// App "normal" (aparece no Dock). Agentes do sistema ficam ocultos se não estiverem tocando.
    let isRegularApp: Bool
    /// Algum processo do app está com o microfone aberto (chamada de voz/vídeo, gravação...).
    let isUsingMic: Bool

    /// Ícone do app (em cache: a lista é redesenhada várias vezes por segundo com o medidor).
    var icon: NSImage { AppIconCache.shared.icon(for: self) }
}

/// Cache dos ícones por processo + bundle ID (o pid pode ser reaproveitado por outro app).
final class AppIconCache: @unchecked Sendable {
    static let shared = AppIconCache()
    private let cache = NSCache<NSString, NSImage>()
    private(set) var lookups = 0

    func icon(for app: AudioApp) -> NSImage {
        let key = "\(app.appPID)|\(app.id)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        lookups += 1
        // Sem o app aberto (ex.: áudio vindo de um serviço do sistema), usa o ícone do .app instalado.
        let icon = NSRunningApplication(processIdentifier: app.appPID)?.icon
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id).map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSWorkspace.shared.icon(for: .application)
        cache.setObject(icon, forKey: key)
        return icon
    }
}

/// Observa a lista de processos de áudio do sistema.
final class AudioProcessMonitor {
    var onChange: (([AudioApp]) -> Void)?

    private let queue = DispatchQueue(label: "Nimbo.Mixer.ProcessMonitor")
    private var listenerBlock: AudioObjectPropertyListenerBlock?
    private var timer: DispatchSourceTimer?
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    /// Processos com listener de "tocando" e "microfone aberto". Assim um app ajustado que
    /// volta a tocar é notado na hora, sem polling (o tap dele pode estar suspenso).
    private var watched: Set<AudioObjectID> = []
    private static let activityAddresses = [
        AudioObjectPropertyAddress(kAudioProcessPropertyIsRunningOutput),
        AudioObjectPropertyAddress(kAudioProcessPropertyIsRunningInput),
    ]

    func start() {
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.refresh() }
        listenerBlock = block
        var address = AudioObjectPropertyAddress(kAudioHardwarePropertyProcessObjectList)
        AudioObjectAddPropertyListenerBlock(.system, &address, queue, block)
        queue.async { [weak self] in self?.refresh() }
    }

    /// "Está tocando" e "microfone aberto" mudam sem alterar a lista: um polling resolve,
    /// mas só quando alguém precisa (aba Volume aberta ou um app sendo ajustado).
    func setPollInterval(_ seconds: TimeInterval?) {
        queue.async { [weak self] in
            guard let self, self.pollInterval != seconds else { return }
            self.pollInterval = seconds
            self.timer?.cancel()
            self.timer = nil
            guard let seconds else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now(), repeating: seconds, leeway: .milliseconds(Int(seconds * 250)))
            timer.setEventHandler { [weak self] in self?.refresh() }
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        queue.sync {
            timer?.cancel()
            timer = nil
            pollInterval = nil
        }
        if let block = listenerBlock {
            var address = AudioObjectPropertyAddress(kAudioHardwarePropertyProcessObjectList)
            AudioObjectRemovePropertyListenerBlock(.system, &address, queue, block)
            queue.sync { watch([], block: block) }
        }
        listenerBlock = nil
    }

    private var lastApps: [AudioApp] = []
    private var pollInterval: TimeInterval?
    /// Dono de cada processo (pid + bundle). Descobrir exige sysctl e NSRunningApplication
    /// por processo; o dono não muda enquanto o processo vive.
    private var owners: [String: ProcessOwner.Owner?] = [:]

    private func refresh() {
        let processes = Self.currentProcesses()
        if let listenerBlock { watch(Set(processes.map(\.objectID)), block: listenerBlock) }
        var alive: [String: ProcessOwner.Owner?] = [:]
        let apps = Self.group(processes, ownPID: ownPID) { process in
            let key = "\(process.pid)|\(process.bundleID)"
            let owner = owners[key] ?? ProcessOwner.owner(for: process)
            alive[key] = .some(owner)
            return owner
        }
        owners = alive
        guard apps != lastApps else { return }
        lastApps = apps
        DispatchQueue.main.async { [weak self] in self?.onChange?(apps) }
    }

    /// Põe listeners nos processos novos e tira dos que sumiram (roda na `queue`).
    private func watch(_ ids: Set<AudioObjectID>, block: @escaping AudioObjectPropertyListenerBlock) {
        for id in watched.subtracting(ids) {
            for var address in Self.activityAddresses {
                AudioObjectRemovePropertyListenerBlock(id, &address, queue, block)
            }
        }
        for id in ids.subtracting(watched) {
            for var address in Self.activityAddresses {
                AudioObjectAddPropertyListenerBlock(id, &address, queue, block)
            }
        }
        watched = ids
    }

    static func currentProcesses() -> [AudioProcess] {
        let ids = (try? AudioObjectID.system.readArray(
            AudioObjectPropertyAddress(kAudioHardwarePropertyProcessObjectList),
            of: AudioObjectID.self
        )) ?? []

        return ids.compactMap { id in
            guard let pid = try? id.read(
                AudioObjectPropertyAddress(kAudioProcessPropertyPID), default: pid_t(-1)
            ), pid > 0 else { return nil }
            let bundleID = (try? id.readString(AudioObjectPropertyAddress(kAudioProcessPropertyBundleID))) ?? ""
            let running = (try? id.read(
                AudioObjectPropertyAddress(kAudioProcessPropertyIsRunningOutput), default: UInt32(0)
            )) ?? 0
            let input = (try? id.read(
                AudioObjectPropertyAddress(kAudioProcessPropertyIsRunningInput), default: UInt32(0)
            )) ?? 0
            return AudioProcess(
                objectID: id, pid: pid, bundleID: bundleID, isRunningOutput: running != 0, isRunningInput: input != 0
            )
        }
    }

    static func currentApps(excluding ownPID: pid_t) -> [AudioApp] {
        group(currentProcesses(), ownPID: ownPID, resolve: ProcessOwner.owner(for:))
    }

    /// Agrupa os processos de áudio no app dono de cada um.
    static func group(
        _ processes: [AudioProcess], ownPID: pid_t, resolve: (AudioProcess) -> ProcessOwner.Owner?
    ) -> [AudioApp] {
        var groups: [String: (name: String, pid: pid_t, regular: Bool, ids: [AudioObjectID], playing: Bool, mic: Bool)] = [:]

        for process in processes where process.pid != ownPID {
            guard let owner = resolve(process) else {
                continue
            }
            if owner.pid == ownPID { continue }
            var group = groups[owner.key] ?? (owner.name, owner.pid, owner.isRegular, [], false, false)
            group.ids.append(process.objectID)
            group.playing = group.playing || process.isRunningOutput
            group.mic = group.mic || process.isRunningInput
            groups[owner.key] = group
        }

        return groups
            .map { key, g in
                AudioApp(
                    id: key, name: g.name, appPID: g.pid, processObjectIDs: g.ids.sorted(),
                    isPlaying: g.playing, isRegularApp: g.regular, isUsingMic: g.mic
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

// MARK: - Descobrir o app "dono" de um processo auxiliar

enum ProcessOwner {
    struct Owner {
        let key: String
        let name: String
        let pid: pid_t
        let isRegular: Bool
    }

    private typealias ResponsibleFn = @convention(c) (pid_t) -> pid_t
    /// `responsibility_get_pid_responsible_for_pid` resolve helpers XPC (ex.: WebKit) até o app.
    private static let responsibleFn: ResponsibleFn? = {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else {
            return nil
        }
        return unsafeBitCast(sym, to: ResponsibleFn.self)
    }()

    /// Serviços do sistema que tocam o áudio de um app. Numa chamada do FaceTime o som sai do
    /// avconferenced (e o toque, do callservicesd), não do processo do FaceTime.
    static let systemAudioServices: [String: (key: String, name: String)] = [
        "com.apple.avconferenced": ("com.apple.FaceTime", "FaceTime"),
        "com.apple.TelephonyUtilities": ("com.apple.FaceTime", "FaceTime"),
    ]

    static func owner(for process: AudioProcess) -> Owner? {
        if let service = systemAudioServices[process.bundleID] {
            let appPID = NSRunningApplication.runningApplications(withBundleIdentifier: service.key).first?.processIdentifier
            return Owner(key: service.key, name: service.name, pid: appPID ?? process.pid, isRegular: true)
        }
        return resolve(pid: process.pid, fallbackBundleID: process.bundleID)
    }

    static func resolve(pid: pid_t, fallbackBundleID: String) -> Owner? {
        var candidates: [pid_t] = []
        if let fn = responsibleFn {
            let r = fn(pid)
            if r > 0 { candidates.append(r) }
        }
        candidates.append(pid)
        var current = pid
        for _ in 0..<8 {
            let parent = parentPID(of: current)
            guard parent > 1 else { break }
            candidates.append(parent)
            current = parent
        }

        // Primeiro candidato que é um app "de verdade" (.app regular).
        for candidate in candidates {
            if let app = NSRunningApplication(processIdentifier: candidate),
               app.activationPolicy == .regular,
               let bundleID = app.bundleIdentifier {
                return Owner(key: bundleID, name: displayName(app, bundleID), pid: candidate, isRegular: true)
            }
        }
        // Senão, qualquer app com bundle (ex.: apps de menu bar).
        for candidate in candidates {
            if let app = NSRunningApplication(processIdentifier: candidate),
               let bundleID = app.bundleIdentifier, app.bundleURL?.pathExtension == "app" {
                return Owner(key: bundleID, name: displayName(app, bundleID), pid: candidate, isRegular: false)
            }
        }
        // Processos sem app (daemons do sistema) são ignorados.
        return nil
    }

    /// Alguns apps (ex.: WhatsApp) trazem caracteres invisíveis de direção no nome.
    private static func displayName(_ app: NSRunningApplication, _ fallback: String) -> String {
        cleanedName(app.localizedName, fallback: fallback)
    }

    static func cleanedName(_ name: String?, fallback: String) -> String {
        let cleaned = (name ?? fallback).trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return cleaned.isEmpty ? fallback : cleaned
    }

    private static func parentPID(of pid: pid_t) -> pid_t {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0, size > 0 else { return -1 }
        return info.kp_eproc.e_ppid
    }
}
