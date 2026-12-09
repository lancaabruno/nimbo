import Foundation

/// Players controlados por Apple Events públicos.
public enum MusicPlayer: String, CaseIterable, Identifiable, Sendable {
    case appleMusic = "com.apple.Music"
    case spotify = "com.spotify.client"
    public var id: String { rawValue }
    public var name: String { self == .appleMusic ? "Apple Music" : "Spotify" }

    /// Notificação pública que o próprio player publica a cada troca de faixa ou de estado.
    /// Ouvi-la não custa nada enquanto nada toca e não exige permissão de Automação.
    public var notificationName: String {
        switch self {
        case .appleMusic: "com.apple.Music.playerInfo"
        case .spotify: "com.spotify.client.PlaybackStateChanged"
        }
    }
}

public struct MusicSnapshot: Equatable, Sendable {
    public let title: String
    public let artist: String
    public let isPlaying: Bool
    public let position: Double
    public let duration: Double

    public init(title: String, artist: String, isPlaying: Bool, position: Double, duration: Double) {
        self.title = title
        self.artist = artist
        self.isPlaying = isPlaying
        self.position = position
        self.duration = duration
    }

    public var progress: Double { duration > 0 ? min(1, max(0, position / duration)) : 0 }
    public var hasTrack: Bool { !title.isEmpty }

    public static func timestamp(_ time: Double) -> String {
        let seconds = time.isFinite ? max(0, Int(time)) : 0
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// Lê o `userInfo` da notificação do player: título, artista, duração e estado, sem Apple
    /// Events e sem permissão. `nil` quando o player parou ou a notificação não traz faixa.
    ///
    /// Os dois players anunciam a duração em milissegundos — diferente do dicionário de Apple
    /// Events, onde só o Spotify usa milissegundos. A posição só vem do Spotify.
    public static func parse(notification userInfo: [AnyHashable: Any], from player: MusicPlayer) -> MusicSnapshot? {
        func text(_ key: String) -> String? { userInfo[key] as? String }
        func number(_ key: String) -> Double? { (userInfo[key] as? NSNumber)?.doubleValue }
        let state = text("Player State") ?? ""
        guard state != "Stopped", let title = text("Name"), !title.isEmpty else { return nil }
        let milliseconds = player == .appleMusic ? number("Total Time") : number("Duration")
        return MusicSnapshot(title: title,
                             artist: text("Artist") ?? "",
                             isPlaying: state == "Playing",
                             position: number("Playback Position") ?? 0,
                             duration: max(0, (milliseconds ?? 0) / 1000))
    }

    /// Mantém a posição já conhecida da mesma faixa. O Apple Music não anuncia a posição, então
    /// uma pausa não deve jogar a barra de progresso para o início até a próxima leitura.
    public func keepingPosition(of previous: MusicSnapshot?) -> MusicSnapshot {
        guard position == 0, let previous, previous.title == title, previous.artist == artist else { return self }
        return MusicSnapshot(title: title, artist: artist, isPlaying: isPlaying,
                             position: previous.position, duration: duration)
    }
}
