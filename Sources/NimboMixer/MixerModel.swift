import AppKit
import Combine
import CoreAudio

struct AppSetting: Codable, Equatable {
    var volume: Float = 1
    var muted: Bool = false

    var isDefault: Bool { abs(volume - 1) < 0.005 && !muted }
    /// Curva suave: 50% ≈ −9 dB (v^1.5). v² caía rápido demais no início do slider.
    /// Abaixo de 100%: curva perceptual. Acima: linear (200% = 2× a amplitude, ~+6 dB).
    var gain: Float {
        if muted { return 0 }
        return volume <= 1 ? pow(volume, 1.5) : volume
    }

    /// Teto do boost. Com 200% o 100% fica no meio do slider.
    static let maxVolume: Float = 2

    /// Limita o volume ao teto (ajustes salvos por versões com teto de 300% caem para 200%).
    func clamped() -> AppSetting {
        var s = self
        s.volume = max(0, min(volume, Self.maxVolume))
        return s
    }
}

struct AudioLevel: Equatable {
    var left: Float
    var right: Float
}

@MainActor
public final class MixerModel: ObservableObject {
    /// Apps tocando, ajustados, com microfone aberto ou fixados.
    @Published private(set) var mainApps: [AudioApp] = []
    /// Apps parados em 100% (seção recolhível "Sem áudio agora").
    @Published private(set) var idleApps: [AudioApp] = []
    var apps: [AudioApp] { mainApps + idleApps }
    @Published private(set) var pinnedApps: Set<String> = []
    @Published private(set) var hiddenApps: Set<String> = []
    /// Seção "Sem áudio agora" aberta (começa recolhida).
    @Published private(set) var showIdleApps = false
    @Published private(set) var settings: [String: AppSetting] = [:]
    /// Falha ao interceptar um app (chave = id do app). O texto é técnico: vai só para o tooltip.
    @Published private(set) var tapErrors: [String: String] = [:]
    /// Pico recente (E, D) da saída de cada app interceptado.
    @Published private(set) var levels: [String: AudioLevel] = [:]

    @Published private(set) var outputName = ""
    /// Saídas que o usuário pode escolher no cabeçalho.
    @Published private(set) var outputDevices: [OutputDeviceInfo] = []
    @Published private(set) var outputDeviceID = AudioDeviceID(kAudioObjectUnknown)
    @Published private(set) var hasMasterControl = false
    @Published var masterVolume: Float = 1
    @Published var masterMuted = false

    /// Permissão "Gravação de Áudio do Sistema". Sem ela nenhum app é interceptado.
    @Published private(set) var permission: PermissionStatus = .authorized
    @Published private(set) var isRequestingPermission = false

    private let env: MixerEnvironment
    private var outputMonitor: OutputDeviceControlling { env.output }
    private(set) var taps: [String: AudioTapping] = [:] {
        didSet { if oldValue.isEmpty != taps.isEmpty { updatePolling() } }
    }
    static let defaultsKey = "mixer.appSettings"
    static let pinnedKey = "mixer.pinnedApps"
    static let hiddenKey = "mixer.hiddenApps"
    static let showIdleKey = "mixer.showIdleApps"
    /// Tempo em 100% antes de desfazer o tap (evita recriar enquanto o slider passa pelo 100%).
    static let releaseDelay: TimeInterval = 0.6
    /// Silêncio antes de suspender o tap de um app ajustado (pausa curta, troca de faixa).
    static let suspendDelay: TimeInterval = 5
    private var pendingSuspend: [String: DispatchWorkItem] = [:]
    private var meterTimer: Timer?
    var isMeterRunning: Bool { meterTimer != nil }
    private var pendingRelease: [String: DispatchWorkItem] = [:]
    /// Última lista recebida do monitor (sem filtro), para reordenar quando o popover abre.
    private var latestApps: [AudioApp] = []
    private var isPanelVisible = false

    /// Mixer real, ligado ao Core Audio. Começa a acompanhar os apps imediatamente:
    /// os ajustes salvos valem mesmo com o painel fechado.
    public convenience init() { self.init(environment: .live()) }

    init(environment: MixerEnvironment) {
        env = environment
        loadSettings()
        pinnedApps = Set(env.defaults.stringArray(forKey: Self.pinnedKey) ?? [])
        hiddenApps = Set(env.defaults.stringArray(forKey: Self.hiddenKey) ?? [])
        showIdleApps = env.defaults.bool(forKey: Self.showIdleKey)
        permission = env.permission.status()

        outputMonitor.onDeviceChange = { [weak self] _ in
            MainActor.assumeIsolated { self?.outputDeviceChanged() }
        }
        outputMonitor.onVolumeChange = { [weak self] volume, muted in
            MainActor.assumeIsolated {
                self?.masterVolume = volume
                self?.masterMuted = muted
            }
        }
        env.appSource.onChange = { [weak self] apps in
            MainActor.assumeIsolated { self?.appsChanged(apps) }
        }
        outputMonitor.onDevicesChange = { [weak self] in
            MainActor.assumeIsolated { self?.refreshOutputDevices() }
        }

        outputMonitor.start()
        env.appSource.start()

        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.tearDownAllTaps() }
        }
    }

    // MARK: - Ações da UI

    func setting(for app: AudioApp) -> AppSetting { settings[app.id] ?? AppSetting() }

    func setVolume(_ volume: Float, for app: AudioApp) {
        var s = setting(for: app)
        s.volume = max(0, min(volume, AppSetting.maxVolume))
        if s.volume > 0.001 { s.muted = false }
        update(s, for: app)
    }

    func toggleMute(for app: AudioApp) {
        var s = setting(for: app)
        s.muted.toggle()
        update(s, for: app)
    }

    func reset(_ app: AudioApp) {
        update(AppSetting(), for: app)
    }

    /// Atalhos de teclado da linha. Apps com o microfone aberto não aceitam ajustes.
    func perform(_ command: RowCommand, on app: AudioApp) {
        guard !app.isUsingMic else { return }
        switch command {
        case .step(let direction):
            setVolume(RowPresentation.steppedVolume(from: setting(for: app), direction: direction), for: app)
        case .toggleMute:
            toggleMute(for: app)
        case .reset:
            reset(app)
        }
    }

    // MARK: - Fixar e ocultar

    func isPinned(_ app: AudioApp) -> Bool { pinnedApps.contains(app.id) }

    /// Fixar no topo / desafixar. Ação do usuário: a lista se reorganiza na hora.
    func togglePin(_ app: AudioApp) {
        if pinnedApps.contains(app.id) { pinnedApps.remove(app.id) } else { pinnedApps.insert(app.id) }
        env.defaults.set(pinnedApps.sorted(), forKey: Self.pinnedKey)
        rebuildLists(stable: true)
    }

    /// Tira o app da lista. O ajuste dele continua valendo.
    func hide(_ app: AudioApp) {
        hiddenApps.insert(app.id)
        pinnedApps.remove(app.id)
        env.defaults.set(hiddenApps.sorted(), forKey: Self.hiddenKey)
        env.defaults.set(pinnedApps.sorted(), forKey: Self.pinnedKey)
        rebuildLists(stable: true)
    }

    func unhideAll() {
        hiddenApps.removeAll()
        env.defaults.set([String](), forKey: Self.hiddenKey)
        rebuildLists(stable: true)
    }

    func setShowIdleApps(_ show: Bool) {
        showIdleApps = show
        env.defaults.set(show, forKey: Self.showIdleKey)
    }

    /// Apps que o teclado percorre (a seção recolhida fica de fora).
    var keyboardOrder: [String] {
        (mainApps + (showIdleApps ? idleApps : [])).map(\.id)
    }

    /// "Voltar tudo para 100%": apaga todos os ajustes, inclusive de apps fechados.
    func resetAll() {
        settings.removeAll()
        saveSettings()
        releaseClosedApps()
        for app in latestApps { applyTap(for: app) }
    }

    /// Ajustes guardados de apps que não estão abertos agora.
    var closedAppSettingsCount: Int {
        let open = Set(latestApps.map(\.id))
        return settings.keys.filter { !open.contains($0) }.count
    }

    func forgetClosedApps() {
        let open = Set(latestApps.map(\.id))
        settings = settings.filter { open.contains($0.key) }
        saveSettings()
        releaseClosedApps()
    }

    /// Troca a saída padrão do sistema. Os taps acompanham pelo aviso de troca do dispositivo.
    func selectOutput(_ id: AudioDeviceID) {
        guard id != outputMonitor.deviceID else { return }
        do {
            try outputMonitor.setDefaultDevice(id)
        } catch {
            NSLog("Nimbo mixer: trocar a saída falhou: \(error)")
        }
    }

    func refreshOutputDevices() {
        outputDevices = outputMonitor.outputDevices
    }

    /// Tenta de novo interceptar um app cujo tap falhou.
    func retry(_ app: AudioApp) {
        applyTap(for: app)
    }

    func setMasterVolume(_ value: Float) {
        masterVolume = value
        outputMonitor.setVolume(value)
        if masterMuted, value > 0 { setMasterMuted(false) }
    }

    func setMasterMuted(_ muted: Bool) {
        masterMuted = muted
        outputMonitor.setMuted(muted)
    }

    /// Chamado pela view quando a aba do mixer aparece ou some.
    public func setPanelVisible(_ visible: Bool) {
        guard visible != isPanelVisible else { return }
        isPanelVisible = visible
        if visible {
            // Reordena só ao abrir: com o popover aberto as linhas não mudam de lugar.
            rebuildLists(stable: false)
            refreshPermission()
            refreshOutputDevices()
            startMeter()
        } else {
            stopMeter()
        }
        updatePolling()
    }

    /// Aba aberta: 1 s. Fechada: só com algum app passando pelo mixer, para notar uma chamada
    /// (microfone aberto) a tempo. Sem nada ajustado, nada fica rodando.
    static let visiblePollInterval: TimeInterval = 1
    static let backgroundPollInterval: TimeInterval = 3

    private func updatePolling() {
        let interval: TimeInterval? = isPanelVisible ? Self.visiblePollInterval
            : taps.isEmpty ? nil : Self.backgroundPollInterval
        env.appSource.setPollInterval(interval)
    }

    // MARK: - Permissão

    /// Botão "Permitir…" do aviso: mostra o pedido do sistema.
    func requestPermission() {
        guard !isRequestingPermission else { return }
        isRequestingPermission = true
        env.permission.request { [weak self] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isRequestingPermission = false
                    self.refreshPermission()
                }
            }
        }
    }

    /// Para a tela de boas-vindas: Gravação de Áudio do Sistema liberada.
    public var hasAudioPermission: Bool { permission == .authorized }

    /// Mostra o pedido do sistema na primeira vez; recusado antes, abre os Ajustes do Sistema.
    public func requestAudioPermission() {
        if permission == .denied { openPermissionSettings() } else { requestPermission() }
    }

    public func refreshAudioPermission() { refreshPermission() }

    func openPermissionSettings() {
        env.permission.openSystemSettings()
    }

    /// Relê a permissão (o usuário pode ter mudado em Ajustes do Sistema).
    func refreshPermission() {
        let previous = permission
        permission = env.permission.status()
        switch permission {
        case .authorized where previous != .authorized:
            for app in latestApps { applyTap(for: app) }
        case .denied, .unknown:
            // Sem permissão o tap entrega silêncio e o app ficaria mudo: devolve o áudio direto.
            tearDownAllTaps()
        default:
            break
        }
    }

    // MARK: - Internos

    private func update(_ setting: AppSetting, for app: AudioApp) {
        settings[app.id] = setting.isDefault ? nil : setting
        saveSettings()
        applyTap(for: app)
    }

    private func appsChanged(_ newApps: [AudioApp]) {
        latestApps = newApps
        rebuildLists(stable: isPanelVisible)

        let alive = Set(newApps.map(\.id))
        releaseClosedApps()
        for key in tapErrors.keys where !alive.contains(key) {
            tapErrors[key] = nil
        }
        for app in newApps { applyTap(for: app) }
    }

    /// Algum app está com o microfone aberto. Criar e destruir dispositivos de áudio mexe na mesma
    /// saída que a chamada usa, então o que puder esperar espera ela terminar.
    private var isCallActive: Bool { latestApps.contains(where: \.isUsingMic) }

    /// Desfaz os taps de apps que fecharam. Durante uma chamada, o tap de um app ajustado fica
    /// guardado (parado): se o app reabrir, o mesmo tap recebe os processos novos.
    private func releaseClosedApps() {
        let alive = Set(latestApps.map(\.id))
        for (id, tap) in taps where !alive.contains(id) {
            if isCallActive, settings[id] != nil {
                tap.setSuspended(true)
                levels[id] = nil
                if tap.isSuspended { continue }
            }
            removeTap(of: id)
        }
    }

    private func visibleApps(_ list: [AudioApp]) -> [AudioApp] {
        list.filter {
            !hiddenApps.contains($0.id) && ($0.isRegularApp || $0.isPlaying || settings[$0.id] != nil)
        }
    }

    /// Vai para a seção principal: tocando, ajustado, com microfone aberto ou fixado.
    private func belongsInMain(_ app: AudioApp) -> Bool {
        pinnedApps.contains(app.id) || app.isPlaying || app.isUsingMic || settings[app.id] != nil
    }

    /// Monta as duas seções. `stable` (popover aberto): as linhas da seção principal não mudam de
    /// lugar nem descem; app que começa a tocar ou abre o microfone sobe para o fim da principal
    /// (senão ficaria escondido na seção recolhida); apps novos entram e apps fechados saem;
    /// fixar/ocultar valem na hora. Mexer no volume de um app parado não o tira do lugar.
    private func rebuildLists(stable: Bool) {
        let visible = visibleApps(latestApps)
        guard stable else {
            mainApps = pinnedFirst(sortedApps(visible.filter(belongsInMain)))
            idleApps = sortedApps(visible.filter { !belongsInMain($0) })
            return
        }
        let wasMain = Set(mainApps.map(\.id))
        let wasIdle = Set(idleApps.map(\.id))
        let main = visible.filter { app in
            if pinnedApps.contains(app.id) { return true }
            if wasMain.contains(app.id) { return true }
            if wasIdle.contains(app.id) { return app.isPlaying || app.isUsingMic }
            return belongsInMain(app)
        }
        let mainIDs = Set(main.map(\.id))
        let idle = visible.filter { !mainIDs.contains($0.id) }
        mainApps = pinnedFirst(keepingOrder(main, previous: mainApps))
        idleApps = keepingOrder(idle, previous: idleApps)
    }

    /// Fixados no topo (por nome); o resto mantém a ordem recebida.
    private func pinnedFirst(_ list: [AudioApp]) -> [AudioApp] {
        let pinned = list.filter { pinnedApps.contains($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return pinned + list.filter { !pinnedApps.contains($0.id) }
    }

    /// Tocando primeiro, depois ordem alfabética.
    private func sortedApps(_ list: [AudioApp]) -> [AudioApp] {
        list.sorted {
            if $0.isPlaying != $1.isPlaying { return $0.isPlaying }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Mantém as linhas existentes onde estão; apps novos entram no fim, ordenados entre si.
    private func keepingOrder(_ list: [AudioApp], previous: [AudioApp]) -> [AudioApp] {
        let position = Dictionary(uniqueKeysWithValues: previous.enumerated().map { ($1.id, $0) })
        let existing = list
            .filter { position[$0.id] != nil }
            .sorted { position[$0.id]! < position[$1.id]! }
        let fresh = sortedApps(list.filter { position[$0.id] == nil })
        return existing + fresh
    }

    private func outputDeviceChanged() {
        outputName = outputMonitor.deviceName
        outputDeviceID = outputMonitor.deviceID
        hasMasterControl = outputMonitor.hasVolumeControl
        refreshOutputDevices()
        // Taps ficam presos ao dispositivo antigo: cada um é recriado no novo antes de o antigo
        // ser desfeito, para o app não tocar sem controle (em 100%) durante a troca.
        for app in latestApps { applyTap(for: app) }
        let waiting = Set(latestApps.filter(canWaitForCallToEnd).map(\.id))
        for (id, tap) in taps where tap.outputDeviceID != outputMonitor.deviceID && !waiting.contains(id) {
            removeTap(of: id)
        }
    }

    /// App ajustado em silêncio durante uma chamada: o tap parado da saída antiga já o mantém mudo,
    /// então a troca de saída espera ele tocar ou a chamada terminar.
    private func canWaitForCallToEnd(_ app: AudioApp) -> Bool {
        guard isCallActive, !app.isPlaying, !app.isUsingMic, settings[app.id] != nil,
              outputMonitor.deviceID != kAudioObjectUnknown, let tap = taps[app.id] else { return false }
        tap.setSuspended(true)
        levels[app.id] = nil
        return tap.isSuspended
    }

    /// Cria, atualiza ou recria o tap de um app conforme a configuração dele e o deixa rodando
    /// só enquanto o app toca.
    private func applyTap(for app: AudioApp) {
        configureTap(for: app)
        syncActivity(of: app)
    }

    /// Tap de app em silêncio fica suspenso: o app continua mudo (nada em 100%), mas o
    /// dispositivo de saída e o thread de tempo real descansam. Ao voltar a tocar, retoma na hora.
    private func syncActivity(of app: AudioApp) {
        guard let tap = taps[app.id] else {
            pendingSuspend[app.id]?.cancel()
            pendingSuspend[app.id] = nil
            return
        }
        if app.isPlaying {
            pendingSuspend[app.id]?.cancel()
            pendingSuspend[app.id] = nil
            tap.setSuspended(false)
            return
        }
        guard !tap.isSuspended, pendingSuspend[app.id] == nil else { return }
        let id = app.id
        let work = DispatchWorkItem { [weak self, weak tap] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pendingSuspend[id] = nil
                guard let tap, self.taps[id] === tap,
                      self.latestApps.first(where: { $0.id == id })?.isPlaying != true else { return }
                tap.setSuspended(true)
                self.levels[id] = nil
            }
        }
        pendingSuspend[id] = work
        env.scheduler.schedule(after: Self.suspendDelay, work)
    }

    private func configureTap(for app: AudioApp) {
        let s = setting(for: app)
        let outputID = outputMonitor.deviceID

        pendingRelease[app.id]?.cancel()
        pendingRelease[app.id] = nil

        // App em chamada (microfone aberto): nunca intercepta. O áudio que sai pelo mixer
        // sofreria o ducking da própria chamada (~18%) e atrapalharia o cancelamento de eco.
        // A configuração fica guardada e volta a valer quando a chamada termina.
        if app.isUsingMic {
            tapErrors[app.id] = nil
            removeTap(of: app.id)
            return
        }

        if let tap = taps[app.id] {
            if tap.outputDeviceID == outputID || canWaitForCallToEnd(app) {
                if tap.processObjectIDs != app.processObjectIDs {
                    do {
                        try tap.updateProcesses(app.processObjectIDs)
                    } catch {
                        if s.isDefault { removeTap(of: app.id) } else { replaceTap(tap, for: app, on: outputID, gain: s.gain) }
                        return
                    }
                }
                tap.targetGain = s.gain
                if s.isDefault { scheduleRelease(of: app.id) }
                return
            }
            // Saída mudou.
            if s.isDefault || outputID == kAudioObjectUnknown {
                removeTap(of: app.id)
            } else {
                replaceTap(tap, for: app, on: outputID, gain: s.gain)
            }
            return
        }

        // Só intercepta apps que o usuário alterou — os demais tocam direto, sem latência extra.
        guard !s.isDefault, outputID != kAudioObjectUnknown else {
            tapErrors[app.id] = nil
            return
        }

        // Sem permissão o ajuste fica salvo e vale assim que ela for concedida.
        switch permission {
        case .authorized:
            break
        case .unknown:
            requestPermission()
            return
        case .denied:
            return
        }

        do {
            taps[app.id] = try env.makeTap(app.processObjectIDs, outputID, s.gain, !app.isPlaying)
            tapErrors[app.id] = nil
        } catch {
            tapErrors[app.id] = "\(error)"
        }
    }

    /// Troca um tap por outro sem deixar o app tocar sem controle no meio.
    /// Na mesma saída, o antigo é levado a silêncio antes (evita som dobrado); se o novo
    /// falhar, o antigo continua valendo. Em outra saída, o antigo só é desfeito depois.
    private func replaceTap(_ old: AudioTapping, for app: AudioApp, on outputID: AudioDeviceID, gain: Float) {
        let sameDevice = old.outputDeviceID == outputID
        let previousGain = old.targetGain
        if sameDevice { old.targetGain = 0 }
        do {
            let new = try env.makeTap(app.processObjectIDs, outputID, gain, !app.isPlaying)
            old.stop()
            taps[app.id] = new
            tapErrors[app.id] = nil
        } catch {
            tapErrors[app.id] = "\(error)"
            if sameDevice {
                old.targetGain = previousGain
            } else {
                removeTap(of: app.id)
            }
        }
    }

    private func removeTap(of id: String) {
        guard let tap = taps[id] else { return }
        tap.stop()
        taps[id] = nil
        levels[id] = nil
    }

    /// Em 100% o app volta a tocar direto, sem passar pelo mixer. Isso importa: o áudio que sai
    /// pelo nosso processo sofre o ducking de apps em chamada (ex.: WhatsApp reduz outros
    /// clientes a ~18%), inclusive a voz do próprio app de chamada. O atraso evita
    /// destruir/recriar o tap enquanto o slider passa pelo 100%.
    private func scheduleRelease(of id: String) {
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.settings[id] == nil, let tap = self.taps[id] else { return }
                tap.stop()
                self.taps[id] = nil
                self.levels[id] = nil
                self.pendingRelease[id] = nil
            }
        }
        pendingRelease[id] = work
        env.scheduler.schedule(after: Self.releaseDelay, work)
    }

    // MARK: - Medidor (só roda com o popover visível)

    private func startMeter() {
        guard meterTimer == nil else { return }
        meterTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateLevels() }
        }
    }

    private func stopMeter() {
        meterTimer?.invalidate()
        meterTimer = nil
    }

    func updateLevels() {
        let newLevels = taps.filter { !$0.value.isSuspended }.mapValues { tap in
            let p = tap.outputPeaks
            return AudioLevel(left: p.left, right: p.right)
        }
        if newLevels != levels { levels = newLevels }
    }

    /// Desfaz todos os taps (troca de saída e ao sair do app): os apps voltam a tocar direto.
    public func tearDownAllTaps() {
        for tap in taps.values { tap.stop() }
        taps.removeAll()
        levels.removeAll()
    }

    private func loadSettings() {
        guard let data = env.defaults.data(forKey: Self.defaultsKey),
              let decoded = try? JSONDecoder().decode([String: AppSetting].self, from: data) else { return }
        settings = decoded.mapValues { $0.clamped() }
    }

    private func saveSettings() {
        if let data = try? JSONEncoder().encode(settings) {
            env.defaults.set(data, forKey: Self.defaultsKey)
        }
    }
}
