import AppKit
import Foundation

/// Estado da permissão "Gravação de Áudio do Sistema" (necessária para interceptar apps).
enum PermissionStatus: Equatable {
    case authorized
    case denied
    /// O usuário ainda não respondeu ao pedido do sistema.
    case unknown
}

protocol AudioCapturePermission {
    func status() -> PermissionStatus
    /// Mostra o pedido do sistema. O callback pode chegar em qualquer fila.
    func request(_ completion: @escaping (Bool) -> Void)
    func openSystemSettings()
}

/// Consulta o TCC (o banco de permissões do macOS). Não há API pública para esta permissão;
/// sem os símbolos, assume "autorizado" e o próprio sistema pede na criação do tap.
struct TCCAudioCapturePermission: AudioCapturePermission {
    private static let service = "kTCCServiceAudioCapture" as CFString
    private static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture")!

    private typealias PreflightFn = @convention(c) (CFString, CFDictionary?) -> Int
    private typealias RequestFn = @convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void

    private static let handle = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW)

    private static let preflight: PreflightFn? = {
        guard let handle, let sym = dlsym(handle, "TCCAccessPreflight") else { return nil }
        return unsafeBitCast(sym, to: PreflightFn.self)
    }()

    private static let requestAccess: RequestFn? = {
        guard let handle, let sym = dlsym(handle, "TCCAccessRequest") else { return nil }
        return unsafeBitCast(sym, to: RequestFn.self)
    }()

    func status() -> PermissionStatus {
        guard let preflight = Self.preflight else { return .authorized }
        switch preflight(Self.service, nil) {
        case 0: return .authorized
        case 1: return .denied
        default: return .unknown
        }
    }

    func request(_ completion: @escaping (Bool) -> Void) {
        guard let requestAccess = Self.requestAccess else { completion(true); return }
        requestAccess(Self.service, nil) { granted in completion(granted) }
    }

    func openSystemSettings() {
        NSWorkspace.shared.open(Self.settingsURL)
    }
}
