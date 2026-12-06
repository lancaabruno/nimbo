import AppKit
import CoreAudio

/// Modos de linha de comando (`--list`, `--diagnose`) e a proteção contra duas instâncias.
enum Diagnostics {
    enum Launch: Equatable {
        /// `--list`: lista os apps com áudio e sai (não mexe em nada).
        case list
        /// `--diagnose <bundleID>`: passa o app pelo tap em 100% por 4 s.
        case diagnose(String)
        /// `--diagnose` sem bundle ID.
        case diagnoseMissingID
        /// Barra de menus normal.
        case menuBar
    }

    static func parse(_ arguments: [String]) -> Launch {
        if arguments.contains("--list") { return .list }
        if let i = arguments.firstIndex(of: "--diagnose") {
            let next = arguments.index(after: i)
            guard next < arguments.endIndex, !arguments[next].hasPrefix("--") else { return .diagnoseMissingID }
            return .diagnose(arguments[next])
        }
        return .menuBar
    }

    /// Outras instâncias do Nimbo rodando (duas instâncias interceptariam o mesmo app).
    static func otherInstances(
        ownPID: pid_t, bundleID: String, running: [(pid: pid_t, bundleID: String?)]
    ) -> [pid_t] {
        running.filter { $0.bundleID == bundleID && $0.pid != ownPID }.map(\.pid)
    }

    static func runningInstances(bundleID: String) -> [(pid: pid_t, bundleID: String?)] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .map { ($0.processIdentifier, $0.bundleIdentifier) }
    }

    /// Linhas do `--list`, sem o próprio Nimbo.
    static func listLines(_ apps: [AudioApp], ownBundleID: String?) -> [String] {
        apps
            .filter { $0.id != ownBundleID }
            .map { app in
                "\(app.isPlaying ? "▶︎" : " ")\(app.isUsingMic ? "🎙" : " ") \(app.name) [\(app.id)] processos=\(app.processObjectIDs)"
            }
    }

    static let otherInstanceMessage = "Feche o Nimbo antes do diagnóstico: duas instâncias interceptariam o mesmo app."
}

/// Modos de diagnóstico do mixer pela linha de comando, antes de o Nimbo abrir o painel.
public enum MixerCommandLine {
    /// Executa `--list` ou `--diagnose` e encerra o processo. Na abertura normal, retorna.
    public static func runIfRequested(_ arguments: [String] = CommandLine.arguments) {
        let launch = Diagnostics.parse(arguments)
        guard launch != .menuBar else { return }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let bundleID = Bundle.main.bundleIdentifier ?? "com.lancaabruno.nimbo"
        switch launch {
        case .list:
            let apps = AudioProcessMonitor.currentApps(excluding: ownPID)
            Diagnostics.listLines(apps, ownBundleID: bundleID).forEach { print($0) }
            exit(0)
        case .diagnose(let target):
            let others = Diagnostics.otherInstances(
                ownPID: ownPID, bundleID: bundleID, running: Diagnostics.runningInstances(bundleID: bundleID)
            )
            guard others.isEmpty else {
                print(Diagnostics.otherInstanceMessage)
                exit(1)
            }
            diagnose(bundleID: target)
            exit(0)
        case .diagnoseMissingID:
            print("Uso: Nimbo --diagnose <bundle ID>   (veja os IDs com --list)")
            exit(2)
        case .menuBar:
            return
        }
    }

    /// Passa o app pelo mixer em 100% por 4 s e mostra o layout dos streams e o pico de cada canal.
    private static func diagnose(bundleID: String) {
        let apps = AudioProcessMonitor.currentApps(excluding: ProcessInfo.processInfo.processIdentifier)
        guard let app = apps.first(where: { $0.id == bundleID }) else {
            print("App \(bundleID) não encontrado"); return
        }
        do {
            let output = try AudioDevices.defaultOutputDevice()
            print("Saída: \(AudioDevices.name(of: output)) entrada=\(AudioDevices.streamChannels(of: output, scope: kAudioObjectPropertyScopeInput)) saída=\(AudioDevices.streamChannels(of: output, scope: kAudioObjectPropertyScopeOutput))")
            let tap = try ProcessTap(processObjectIDs: app.processObjectIDs, outputDeviceID: output, gain: 1)
            print(tap.layoutDescription)
            for _ in 0..<8 {
                Thread.sleep(forTimeInterval: 0.5)
                let p = tap.outputPeaks
                let f = tap.lastFrameCounts
                print(String(format: "pico  E=%.3f  D=%.3f  frames entrada=%d saída=%d", p.left, p.right, f.input, f.output))
            }
            tap.stop()
        } catch {
            print("Erro: \(error)")
        }
    }
}
