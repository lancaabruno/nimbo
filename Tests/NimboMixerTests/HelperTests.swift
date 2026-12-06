import CoreAudio
import Testing
@testable import NimboMixer

@Suite("Erros do Core Audio")
struct CoreAudioErrorTests {
    @Test("Código four-CC legível")
    func fourCC() {
        // 'nope' = 0x6E6F7065
        let error = CoreAudioError(status: OSStatus(bitPattern: 0x6E6F_7065), context: "AudioDeviceStart")
        #expect(error.description == "AudioDeviceStart falhou ('nope')")
    }

    @Test("Código numérico quando não é four-CC")
    func numeric() {
        #expect(CoreAudioError(status: -50, context: "Leitura").description == "Leitura falhou (-50)")
    }

    @Test("check() lança só quando o status não é noErr")
    func check() throws {
        try NimboMixer.check(noErr, "ok")
        #expect(throws: CoreAudioError.self) { try NimboMixer.check(-1, "falha") }
    }
}

@Suite("Nome dos apps")
struct AppNameTests {
    @Test("Remove caracteres invisíveis de direção (ex.: WhatsApp)")
    func stripsDirectionMarks() {
        #expect(ProcessOwner.cleanedName("\u{200E}WhatsApp", fallback: "net.whatsapp.WhatsApp") == "WhatsApp")
        #expect(ProcessOwner.cleanedName("\u{202A}Zoom\u{202C}", fallback: "us.zoom.xos") == "Zoom")
    }

    @Test("Remove espaços nas pontas")
    func trims() {
        #expect(ProcessOwner.cleanedName("  Spotify \n", fallback: "x") == "Spotify")
    }

    @Test("Sem nome (ou só invisíveis) usa o bundle ID", arguments: [nil, "", "   ", "\u{200E}"] as [String?])
    func fallback(name: String?) {
        #expect(ProcessOwner.cleanedName(name, fallback: "com.app.id") == "com.app.id")
    }
}
