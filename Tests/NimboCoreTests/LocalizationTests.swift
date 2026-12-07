import Testing
@testable import NimboCore

@Suite("Idioma")
struct LocalizationTests {
    @Test("Segue o primeiro idioma do macOS que o Nimbo fala", arguments: [
        (["pt-BR", "en-US"], AppLanguage.portuguese),
        (["en-GB", "pt-BR"], .english),
        (["fr-FR", "pt-PT"], .portuguese),
        (["ja-JP"], .english),
        ([], .english),
    ])
    func preferred(languages: [String], expected: AppLanguage) {
        #expect(AppLanguage.preferred(from: languages) == expected)
    }

}
