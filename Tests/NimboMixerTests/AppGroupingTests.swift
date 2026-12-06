import CoreAudio
import Testing
@testable import NimboMixer

@Suite("Agrupamento de processos no app dono")
struct AppGroupingTests {
    private func process(
        _ id: AudioObjectID, pid: pid_t, bundle: String, output: Bool = false, input: Bool = false
    ) -> AudioProcess {
        AudioProcess(objectID: id, pid: pid, bundleID: bundle, isRunningOutput: output, isRunningInput: input)
    }

    private func owner(_ key: String, _ name: String, pid: pid_t, regular: Bool = true) -> ProcessOwner.Owner {
        ProcessOwner.Owner(key: key, name: name, pid: pid, isRegular: regular)
    }

    @Test("Chamada do FaceTime: o áudio do avconferenced entra na linha do FaceTime, com microfone em uso")
    func faceTimeCall() throws {
        // Como no Mac real durante uma chamada: o app FaceTime parado, o avconferenced tocando e gravando.
        let processes = [
            process(177, pid: 64324, bundle: "com.apple.FaceTime"),
            process(165, pid: 89335, bundle: "com.apple.avconferenced", output: true, input: true),
            process(173, pid: 29431, bundle: "com.apple.TelephonyUtilities"),
        ]
        let apps = AudioProcessMonitor.group(processes, ownPID: 1) { p in
            if let service = ProcessOwner.systemAudioServices[p.bundleID] {
                return self.owner(service.key, service.name, pid: 64324)
            }
            return p.bundleID == "com.apple.FaceTime" ? self.owner("com.apple.FaceTime", "FaceTime", pid: 64324) : nil
        }
        let faceTime = try #require(apps.first)
        #expect(apps.count == 1)
        #expect(faceTime.id == "com.apple.FaceTime")
        #expect(faceTime.processObjectIDs == [165, 173, 177])
        #expect(faceTime.isPlaying)
        #expect(faceTime.isUsingMic)
        #expect(faceTime.appPID == 64324)
    }

    @Test("Serviços de chamada do sistema são atribuídos ao FaceTime")
    func systemServicesMapping() throws {
        for bundle in ["com.apple.avconferenced", "com.apple.TelephonyUtilities"] {
            let owner = try #require(ProcessOwner.owner(for: process(1, pid: 99_999, bundle: bundle)))
            #expect(owner.key == "com.apple.FaceTime")
            #expect(owner.name == "FaceTime")
            #expect(owner.isRegular)
        }
    }

    @Test("Outros daemons continuam fora da lista")
    func otherDaemonsIgnored() {
        #expect(ProcessOwner.systemAudioServices["com.apple.CoreSpeech"] == nil)
        #expect(ProcessOwner.owner(for: process(1, pid: 999_999, bundle: "com.apple.CoreSpeech")) == nil)
    }

    @Test("Helpers do mesmo app viram uma linha só; tocando e microfone somam")
    func helpersMerge() throws {
        let processes = [
            process(10, pid: 100, bundle: "com.google.Chrome"),
            process(11, pid: 101, bundle: "com.google.Chrome.helper", output: true),
            process(12, pid: 102, bundle: "com.google.Chrome.helper", input: true),
            process(20, pid: 200, bundle: "com.spotify.client", output: true),
        ]
        let apps = AudioProcessMonitor.group(processes, ownPID: 1) { p in
            p.bundleID.hasPrefix("com.google.Chrome")
                ? self.owner("com.google.Chrome", "Google Chrome", pid: 100)
                : self.owner(p.bundleID, "Spotify", pid: p.pid)
        }
        let chrome = try #require(apps.first { $0.id == "com.google.Chrome" })
        #expect(chrome.processObjectIDs == [10, 11, 12])
        #expect(chrome.isPlaying)
        #expect(chrome.isUsingMic)
        #expect(apps.map(\.name) == ["Google Chrome", "Spotify"])
    }

    @Test("O próprio Nimbo e processos sem dono ficam de fora")
    func excludesOwnAndOrphans() {
        let processes = [
            process(1, pid: 500, bundle: "com.lancaabruno.nimbo", output: true),
            process(2, pid: 600, bundle: "com.helper.of.mixer", output: true),
            process(3, pid: 700, bundle: "daemon", output: true),
        ]
        let apps = AudioProcessMonitor.group(processes, ownPID: 500) { p in
            switch p.pid {
            case 600: return self.owner("com.lancaabruno.nimbo", "Nimbo", pid: 500)
            default: return nil
            }
        }
        #expect(apps.isEmpty)
    }

    @Test("Ícone de app que não está aberto vem do .app instalado")
    func iconFromInstalledApp() {
        let ghost = AudioApp(id: "com.apple.FaceTime", name: "FaceTime", appPID: 999_999, processObjectIDs: [], isPlaying: true, isRegularApp: true, isUsingMic: true)
        let icon = AppIconCache().icon(for: ghost)
        #expect(icon.size.width > 0)
    }
}
