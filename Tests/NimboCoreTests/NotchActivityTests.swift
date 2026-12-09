import XCTest
@testable import NimboCore

final class NotchActivityTests: XCTestCase {
    private func activity(_ kind: NotchActivity.Kind, _ priority: ActivityPriority,
                          detail: String? = nil) -> NotchActivity {
        NotchActivity(kind: kind, priority: priority, symbol: "circle", detail: detail,
                      accessibilityLabel: kind.rawValue)
    }

    // MARK: Prioridade

    func testLiveActivityComesBeforeMusicAndAgents() {
        let front = NotchActivityResolver.front(of: [
            activity(.agent, .agents),
            activity(.music, .music),
            activity(.focus, .liveActivity),
        ])
        XCTAssertEqual(front?.kind, .focus)
    }

    func testMusicComesBeforeAgents() {
        let front = NotchActivityResolver.front(of: [activity(.agent, .agents), activity(.music, .music)])
        XCTAssertEqual(front?.kind, .music)
    }

    func testAgentsKeepThePlaceWhenNothingElseIsLive() {
        XCTAssertEqual(NotchActivityResolver.front(of: [activity(.agent, .agents)])?.kind, .agent)
    }

    func testNothingLiveLeavesNoFrontActivity() {
        XCTAssertNil(NotchActivityResolver.front(of: []))
    }

    /// Empate na mesma prioridade: quem chegou primeiro fica (tomada antes do foco).
    func testTieKeepsTheGivenOrder() {
        let front = NotchActivityResolver.front(of: [
            activity(.charging, .liveActivity),
            activity(.focus, .liveActivity),
        ])
        XCTAssertEqual(front?.kind, .charging)
    }

    func testPriorityOrder() {
        XCTAssertTrue(ActivityPriority.liveActivity < .music)
        XCTAssertTrue(ActivityPriority.music < .agents)
    }

    // MARK: Largura da notch recolhida

    func testAgentsDoNotWidenTheCollapsedNotch() {
        XCTAssertEqual(activity(.agent, .agents).collapsedExtraWidth, 0)
    }

    func testLiveContentWidensTheCollapsedNotch() {
        for kind in [NotchActivity.Kind.music, .charging, .focus] {
            XCTAssertGreaterThan(activity(kind, .liveActivity).collapsedExtraWidth, 0, "\(kind)")
        }
    }

    func testTheCountdownAsksForTheMostWidth() {
        let focus = activity(.focus, .liveActivity).collapsedExtraWidth
        XCTAssertGreaterThan(focus, activity(.charging, .liveActivity).collapsedExtraWidth)
        XCTAssertGreaterThan(focus, activity(.music, .music).collapsedExtraWidth)
    }
}

final class MusicNotificationTests: XCTestCase {
    func testAppleMusicAnnouncesTrackInMilliseconds() {
        let track = MusicSnapshot.parse(notification: [
            "Name": "Cais", "Artist": "Milton Nascimento",
            "Player State": "Playing", "Total Time": 214_000,
        ], from: .appleMusic)
        XCTAssertEqual(track?.title, "Cais")
        XCTAssertEqual(track?.artist, "Milton Nascimento")
        XCTAssertEqual(track?.isPlaying, true)
        XCTAssertEqual(track?.duration, 214)
        // O Apple Music não anuncia a posição.
        XCTAssertEqual(track?.position, 0)
    }

    func testSpotifyAnnouncesPositionAndDuration() {
        let track = MusicSnapshot.parse(notification: [
            "Name": "Clube da Esquina nº 2", "Artist": "Lô Borges",
            "Player State": "Paused", "Duration": 190_000, "Playback Position": 42.5,
        ], from: .spotify)
        XCTAssertEqual(track?.isPlaying, false)
        XCTAssertEqual(track?.duration, 190)
        XCTAssertEqual(track?.position ?? 0, 42.5, accuracy: 0.001)
        XCTAssertEqual(track?.progress ?? 0, 42.5 / 190, accuracy: 0.001)
    }

    func testStoppedPlayerHasNoTrack() {
        XCTAssertNil(MusicSnapshot.parse(notification: ["Player State": "Stopped"], from: .appleMusic))
    }

    func testNotificationWithoutATitleIsIgnored() {
        XCTAssertNil(MusicSnapshot.parse(notification: ["Player State": "Playing"], from: .spotify))
        XCTAssertNil(MusicSnapshot.parse(notification: ["Player State": "Playing", "Name": ""], from: .spotify))
    }

    func testMissingDurationIsZeroNotNegative() {
        let track = MusicSnapshot.parse(notification: ["Name": "Ponta de Areia", "Player State": "Playing"],
                                        from: .appleMusic)
        XCTAssertEqual(track?.duration, 0)
        XCTAssertEqual(track?.progress, 0)
        XCTAssertEqual(track?.artist, "")
    }

    /// Pausar no Apple Music não traz a posição: a barra de progresso não deve voltar ao início.
    func testPausingKeepsThePositionOfTheSameTrack() {
        let playing = MusicSnapshot(title: "Cais", artist: "Milton", isPlaying: true, position: 80, duration: 214)
        let paused = MusicSnapshot(title: "Cais", artist: "Milton", isPlaying: false, position: 0, duration: 214)
        let merged = paused.keepingPosition(of: playing)
        XCTAssertEqual(merged.position, 80)
        XCTAssertFalse(merged.isPlaying)
    }

    func testANewTrackStartsFromTheBeginning() {
        let previous = MusicSnapshot(title: "Cais", artist: "Milton", isPlaying: true, position: 80, duration: 214)
        let next = MusicSnapshot(title: "Nada Será Como Antes", artist: "Milton", isPlaying: true,
                                 position: 0, duration: 200)
        XCTAssertEqual(next.keepingPosition(of: previous).position, 0)
    }

    func testAKnownPositionIsNeverOverwritten() {
        let previous = MusicSnapshot(title: "Cais", artist: "Milton", isPlaying: true, position: 80, duration: 214)
        let next = MusicSnapshot(title: "Cais", artist: "Milton", isPlaying: true, position: 12, duration: 214)
        XCTAssertEqual(next.keepingPosition(of: previous).position, 12)
    }

    func testEachPlayerHasItsOwnPublicNotification() {
        XCTAssertEqual(MusicPlayer.appleMusic.notificationName, "com.apple.Music.playerInfo")
        XCTAssertEqual(MusicPlayer.spotify.notificationName, "com.spotify.client.PlaybackStateChanged")
    }
}
