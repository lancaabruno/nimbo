import AppKit
import Carbon
import Observation
import NimboCore

enum PlaybackCommand: String, Sendable { case toggle = "playpause", previous = "previous track", next = "next track" }

/// Apple events stay off the UI thread and are serialized. No private MediaRemote APIs.
private actor MusicAutomation {
    func permission(for player: MusicPlayer, request: Bool) -> OSStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: player.rawValue)
        return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, request)
    }

    func snapshot(for player: MusicPlayer) throws -> MusicSnapshot {
        let result = try execute("""
            with timeout of 3 seconds
                tell application id "\(player.rawValue)"
                    set currentState to player state as text
                    try
                        set songTitle to name of current track as text
                        set songArtist to artist of current track as text
                        set songDuration to duration of current track as real
                        set songPosition to player position as real
                        return {currentState, songTitle, songArtist, songDuration, songPosition}
                    on error
                        return {currentState, "", "", 0, 0}
                    end try
                end tell
            end timeout
            """)
        let duration = result.atIndex(4)?.doubleValue ?? 0
        return MusicSnapshot(title: result.atIndex(2)?.stringValue ?? "",
                             artist: result.atIndex(3)?.stringValue ?? "",
                             isPlaying: result.atIndex(1)?.stringValue == "playing",
                             position: result.atIndex(5)?.doubleValue ?? 0,
                             duration: player == .spotify ? duration / 1000 : duration)
    }

    /// Capa da faixa atual. O Music entrega os bytes da imagem; o Spotify só a URL.
    func artwork(for player: MusicPlayer) async -> Data? {
        switch player {
        case .appleMusic:
            let result = try? execute("""
                with timeout of 3 seconds
                    tell application id "\(player.rawValue)"
                        try
                            return raw data of artwork 1 of current track
                        on error
                            return data of artwork 1 of current track
                        end try
                    end tell
                end timeout
                """)
            guard let data = result?.data, !data.isEmpty else { return nil }
            return data
        case .spotify:
            let result = try? execute("""
                with timeout of 3 seconds
                    tell application id "\(player.rawValue)" to return artwork url of current track
                end timeout
                """)
            guard let string = result?.stringValue, let url = URL(string: string),
                  url.scheme == "https" else { return nil }
            return try? await URLSession.shared.data(from: url).0
        }
    }

    func send(_ command: PlaybackCommand, to player: MusicPlayer) throws {
        _ = try execute("""
            with timeout of 3 seconds
                tell application id "\(player.rawValue)" to \(command.rawValue)
            end timeout
            """)
    }

    private func execute(_ source: String) throws -> NSAppleEventDescriptor {
        guard let script = NSAppleScript(source: source) else { throw AutomationError.failed }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if error != nil { throw AutomationError.failed }
        return result
    }
    private enum AutomationError: Error { case failed }
}

@MainActor @Observable
final class MusicService {
    private(set) var player: MusicPlayer
    private(set) var snapshot: MusicSnapshot?
    private(set) var isRunning = false
    private(set) var isAuthorized = false
    private(set) var isBusy = false
    private(set) var message: String?
    private(set) var artwork: NSImage?
    @ObservationIgnored private let automation = MusicAutomation()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var isRefreshing = false
    /// Faixa cuja capa já foi buscada: a capa só é pedida de novo quando a faixa muda.
    @ObservationIgnored private var artworkKey: String?
    @ObservationIgnored private var artworkAttempts = 0
    @ObservationIgnored private var playerObservers: [PlayerObserver] = []

    init() {
        player = MusicPlayer(rawValue: UserDefaults.standard.string(forKey: "music.player") ?? "") ?? .appleMusic
        observePlayers()
        // O player só anuncia trocas: o que já tocava quando o Nimbo abriu vem de uma leitura
        // (com a permissão de Automação já dada; sem ela, a notch espera o próximo anúncio).
        Task { [weak self] in await self?.refresh() }
    }

    /// A faixa tocando agora. Nada em pausa: a notch recolhida só mostra o que está ao vivo.
    var nowPlaying: MusicSnapshot? {
        guard let snapshot, snapshot.isPlaying, snapshot.hasTrack else { return nil }
        return snapshot
    }

    /// Os players anunciam cada troca de faixa e de estado. Ouvir não custa nada enquanto nada
    /// toca, dispensa a permissão de Automação para só mostrar a faixa e mantém a notch
    /// recolhida em dia sem consultar ninguém.
    ///
    /// Entrega imediata: o AppKit pode suspender as notificações distribuídas de um app inativo,
    /// e o Nimbo, sem Dock, passa quase todo o tempo inativo.
    private func observePlayers() {
        let center = DistributedNotificationCenter.default()
        for candidate in MusicPlayer.allCases {
            let observer = PlayerObserver(player: candidate) { [weak self] announced in
                self?.receive(announced, from: candidate)
            }
            center.addObserver(observer, selector: #selector(PlayerObserver.announced(_:)),
                               name: Notification.Name(candidate.notificationName), object: nil,
                               suspensionBehavior: .deliverImmediately)
            playerObservers.append(observer)
        }
    }

    /// Faixa recém-anunciada pelo player, direto do `userInfo`: sem Apple Events.
    /// O player que começa a tocar passa a ser o do Nimbo: quem ouve no Spotify com o Music
    /// escolhido (o padrão) não ficaria sem nada na notch.
    private func receive(_ announced: MusicSnapshot?, from source: MusicPlayer) {
        if source != player {
            guard announced?.isPlaying == true else { return }
            player = source
            UserDefaults.standard.set(source.rawValue, forKey: "music.player")
            isAuthorized = false
            clearArtwork()
        }
        isRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: source.rawValue).isEmpty
        guard let announced else {
            snapshot = nil
            clearArtwork()
            return
        }
        snapshot = announced.keepingPosition(of: snapshot)
        message = nil
        // Capa e posição exata só vêm por Apple Events: um por troca de faixa, nunca em laço.
        Task { [weak self] in await self?.refresh() }
    }

    /// Só consulta o player com a aba Música aberta, para a posição da faixa e a capa: cada
    /// consulta é um Apple Event que acorda o Music ou o Spotify. O estado chega por notificação.
    func setVisible(_ visible: Bool) {
        refreshTask?.cancel()
        refreshTask = nil
        guard visible else { return }
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                let interval = self?.isAuthorized == true ? 3 : 10
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    func select(_ player: MusicPlayer) {
        guard self.player != player else { return }
        self.player = player
        UserDefaults.standard.set(player.rawValue, forKey: "music.player")
        snapshot = nil
        clearArtwork()
        isAuthorized = false
        message = nil
        isRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: player.rawValue).isEmpty
        Task { await refresh() }
    }

    func openPlayer() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: player.rawValue) else {
            message = L10n.t("\(player.name) não está instalado neste Mac.", "\(player.name) isn't installed on this Mac.")
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    func connect() async {
        guard !isBusy else { return }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: player.rawValue).isEmpty else { openPlayer(); return }
        let selected = player
        isBusy = true
        defer { isBusy = false }
        let status = await automation.permission(for: selected, request: true)
        guard selected == player else { return }
        isAuthorized = status == noErr
        message = status == noErr ? nil : L10n.t("Permita o Nimbo em Ajustes do Sistema → Privacidade e Segurança → Automação.", "Allow Nimbo in System Settings → Privacy & Security → Automation.")
        await refresh()
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let selected = player
        isRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: selected.rawValue).isEmpty
        guard isRunning else { snapshot = nil; clearArtwork(); isAuthorized = false; return }
        let status = await automation.permission(for: selected, request: false)
        guard selected == player, !Task.isCancelled else { return }
        isAuthorized = status == noErr
        // Sem permissão o Nimbo ainda mostra a faixa que o próprio player anunciou; só não lê a capa.
        guard isAuthorized else { clearArtwork(); return }
        do {
            let result = try await automation.snapshot(for: selected)
            guard selected == player, !Task.isCancelled else { return }
            snapshot = result
            message = nil
            await updateArtwork(for: result, player: selected)
        } catch {
            guard selected == player else { return }
            message = L10n.t("Não foi possível ler \(selected.name). Tente reconectar.", "Couldn't read \(selected.name). Try reconnecting.")
        }
    }

    private func updateArtwork(for track: MusicSnapshot, player selected: MusicPlayer) async {
        guard !track.title.isEmpty else { clearArtwork(); return }
        let key = "\(selected.rawValue)|\(track.title)|\(track.artist)"
        if key == artworkKey {
            // Faixa sem capa (ou ainda carregando): poucas tentativas, para não gastar Apple Events.
            guard artwork == nil, artworkAttempts < 3 else { return }
        } else {
            artworkKey = key
            artworkAttempts = 0
            artwork = nil
        }
        artworkAttempts += 1
        let data = await automation.artwork(for: selected)
        guard artworkKey == key, selected == player else { return }
        artwork = data.flatMap(NSImage.init(data:))
    }

    private func clearArtwork() {
        artwork = nil
        artworkKey = nil
    }

    func send(_ command: PlaybackCommand) async {
        guard isAuthorized, isRunning, !isBusy else { return }
        let selected = player
        isBusy = true
        defer { isBusy = false }
        do {
            try await automation.send(command, to: selected)
            guard player == selected else { return }
            await refresh()
        } catch {
            message = L10n.t("O comando não chegou ao \(selected.name). Tente novamente.", "The command didn't reach \(selected.name). Try again.")
        }
    }

    func stop() {
        refreshTask?.cancel()
        let center = DistributedNotificationCenter.default()
        playerObservers.forEach { center.removeObserver($0) }
        playerObservers.removeAll()
    }
}

/// Alvo dos anúncios de um player: a API de seletor é a que aceita `.deliverImmediately`.
/// Registrado na main, o anúncio chega pelo run loop da main.
@MainActor
private final class PlayerObserver: NSObject {
    nonisolated let player: MusicPlayer
    private let onAnnounce: (MusicSnapshot?) -> Void

    init(player: MusicPlayer, onAnnounce: @escaping (MusicSnapshot?) -> Void) {
        self.player = player
        self.onAnnounce = onAnnounce
    }

    @objc nonisolated func announced(_ note: Notification) {
        // A leitura acontece aqui: o dicionário da notificação não cruza para a main actor.
        let snapshot = MusicSnapshot.parse(notification: note.userInfo ?? [:], from: player)
        MainActor.assumeIsolated { onAnnounce(snapshot) }
    }
}
