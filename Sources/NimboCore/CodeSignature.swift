import Foundation
import Security

/// Assinatura de código de um bundle, para o atualizador aceitar só apps assinados pelo mesmo autor.
/// Os requisitos circulam como texto (o formato do `codesign -r`), que pode cruzar tarefas.
public enum CodeSignature {
    /// Requisito designado do bundle: identificador e certificado de quem assinou, por exemplo
    /// `identifier "com.lancaabruno.nimbo" and certificate leaf = H"…"`. `nil` sem assinatura válida
    /// ou com assinatura ad hoc, que não diz quem assinou e por isso não serve de referência.
    public static func designatedRequirement(of url: URL) -> String? {
        guard let code = staticCode(url), isValid(code, requirement: nil), !isAdHoc(code) else { return nil }
        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(code, [], &requirement) == errSecSuccess, let requirement else { return nil }
        var text: CFString?
        guard SecRequirementCopyString(requirement, [], &text) == errSecSuccess else { return nil }
        return text as String?
    }

    /// Assinatura íntegra (validação estrita, todas as arquiteturas e código aninhado) e, quando dado,
    /// de acordo com `requirement`. Um requisito que não se lê nunca é satisfeito.
    public static func isValid(_ url: URL, satisfying requirement: String? = nil) -> Bool {
        guard let code = staticCode(url) else { return false }
        guard let requirement else { return isValid(code, requirement: nil) }
        var parsed: SecRequirement?
        guard SecRequirementCreateWithString(requirement as CFString, [], &parsed) == errSecSuccess, let parsed else { return false }
        return isValid(code, requirement: parsed)
    }

    /// Assinado ad hoc (`codesign --sign -`): íntegro, mas sem autor.
    public static func isAdHoc(_ url: URL) -> Bool {
        staticCode(url).map(isAdHoc) ?? false
    }

    private static func staticCode(_ url: URL) -> SecStaticCode? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess else { return nil }
        return code
    }

    private static func isValid(_ code: SecStaticCode, requirement: SecRequirement?) -> Bool {
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    private static func isAdHoc(_ code: SecStaticCode) -> Bool {
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let flags = (info as? [String: Any])?[kSecCodeInfoFlags as String] as? UInt32 else { return false }
        return flags & SecCodeSignatureFlags.adhoc.rawValue != 0
    }
}
