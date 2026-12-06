import AppKit
import Testing
@testable import NimboMixer

@Suite("Linha de comando e instâncias")
struct DiagnosticsTests {
    @Test("Lê os modos de linha de comando", arguments: [
        (["Nimbo"], Diagnostics.Launch.menuBar),
        (["Nimbo", "--list"], .list),
        (["Nimbo", "--diagnose", "com.spotify.client"], .diagnose("com.spotify.client")),
        (["Nimbo", "--diagnose"], .diagnoseMissingID),
        (["Nimbo", "--diagnose", "--list"], .list),
        (["Nimbo", "--diagnose", "--outro"], .diagnoseMissingID),
        (["Nimbo", "-NSDocumentRevisionsDebugMode", "YES"], .menuBar),
    ])
    func parse(arguments: [String], expected: Diagnostics.Launch) {
        #expect(Diagnostics.parse(arguments) == expected)
    }

    @Test("Encontra outras instâncias do mesmo app, sem contar a própria")
    func otherInstances() {
        let running: [(pid: pid_t, bundleID: String?)] = [
            (10, "com.lancaabruno.nimbo"),
            (20, "com.lancaabruno.nimbo"),
            (30, "com.spotify.client"),
            (40, nil),
        ]
        #expect(Diagnostics.otherInstances(ownPID: 10, bundleID: "com.lancaabruno.nimbo", running: running) == [20])
        #expect(Diagnostics.otherInstances(ownPID: 99, bundleID: "com.lancaabruno.nimbo", running: running) == [10, 20])
        #expect(Diagnostics.otherInstances(ownPID: 10, bundleID: "com.lancaabruno.nimbo", running: [running[0]]).isEmpty)
    }

    @Test("--list não mostra o próprio Nimbo e marca tocando / microfone")
    func listLines() {
        let lines = Diagnostics.listLines([
            app("com.lancaabruno.nimbo", "Nimbo", playing: true, ids: [1]),
            app("com.spotify.client", "Spotify", playing: true, ids: [174, 175]),
            app("net.whatsapp.WhatsApp", "WhatsApp", playing: true, mic: true, ids: [180]),
            app("com.apple.Safari", "Safari", ids: [172]),
        ], ownBundleID: "com.lancaabruno.nimbo")
        #expect(lines == [
            "▶︎  Spotify [com.spotify.client] processos=[174, 175]",
            "▶︎🎙 WhatsApp [net.whatsapp.WhatsApp] processos=[180]",
            "   Safari [com.apple.Safari] processos=[172]",
        ])
    }

    @Test("Mensagem de segunda instância em PT-BR")
    func message() {
        #expect(Diagnostics.otherInstanceMessage.hasPrefix("Feche o Nimbo"))
    }
}

@Suite("Cache de ícones")
struct IconCacheTests {
    @Test("Busca o ícone uma vez por app e reaproveita")
    func cachesPerApp() {
        let cache = AppIconCache()
        let a = app("com.example.a")
        let first = cache.icon(for: a)
        let second = cache.icon(for: a)
        #expect(first === second)
        #expect(cache.lookups == 1)
    }

    @Test("Mesmo pid com outro app (pid reaproveitado) não usa o ícone antigo")
    func keyIncludesBundleID() {
        let cache = AppIconCache()
        _ = cache.icon(for: app("com.example.a"))
        _ = cache.icon(for: app("com.example.b"))
        #expect(cache.lookups == 2)
    }

    @Test("Processo que não existe recebe o ícone genérico de app")
    func fallbackIcon() {
        let ghost = AudioApp(id: "x", name: "x", appPID: 999_999, processObjectIDs: [], isPlaying: false, isRegularApp: true, isUsingMic: false)
        let icon = AppIconCache().icon(for: ghost)
        #expect(icon.size.width > 0)
    }
}
