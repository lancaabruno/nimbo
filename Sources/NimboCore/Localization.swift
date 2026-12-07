import Foundation

/// Idiomas da interface do Nimbo.
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case portuguese = "pt"
    case english = "en"
    public var id: String { rawValue }

    /// Nome do idioma escrito nele mesmo, como no seletor do macOS.
    public var nativeName: String {
        switch self {
        case .portuguese: "Português"
        case .english: "English"
        }
    }

    public var locale: Locale { Locale(identifier: self == .portuguese ? "pt_BR" : "en_US") }

    /// Primeiro idioma preferido do macOS que o Nimbo fala; inglês se nenhum.
    public static func preferred(from languages: [String] = Locale.preferredLanguages) -> AppLanguage {
        for code in languages {
            if code.hasPrefix("pt") { return .portuguese }
            if code.hasPrefix("en") { return .english }
        }
        return .english
    }
}

/// Textos traduzidos ficam juntos no código: `L10n.t("Pausar", "Pause")`.
/// O idioma é global e pode ser lido de qualquer thread (o motor de áudio roda fora da main).
public enum L10n {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _current: AppLanguage = .portuguese

    public static var current: AppLanguage {
        get { lock.withLock { _current } }
        set { lock.withLock { _current = newValue } }
    }

    public static func t(_ portuguese: String, _ english: String) -> String {
        current == .english ? english : portuguese
    }
}
