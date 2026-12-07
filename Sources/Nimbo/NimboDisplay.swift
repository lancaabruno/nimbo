import AppKit
import CoreGraphics

/// Escolhe em qual tela o Nimbo aparece.
/// A escolha é guardada pelo UUID da tela, que continua o mesmo ao desconectar e reconectar o monitor.
@MainActor
enum NimboDisplay {
    /// Valor vazio: automático (tela com notch, senão a tela principal).
    static let automatic = ""
    /// Tela principal do macOS, a que tem a barra de menus.
    static let primary = "primary"
    /// Todas as telas: o Nimbo vai para a tela onde está o mouse.
    static let followPointer = "followPointer"

    /// Tela atual no modo `followPointer`, atualizada pelo `PanelController`.
    static var followedID: String?

    /// Escolha atual, mantida em sincronia por `NimboPreferences`.
    static var choice = automatic

    struct Option: Identifiable, Hashable {
        let id: String
        let name: String
        let hasNotch: Bool
    }

    /// Telas conectadas agora, na ordem do macOS (a principal primeiro).
    static var connected: [Option] {
        NSScreen.screens.compactMap { screen in
            identifier(of: screen).map { Option(id: $0, name: screen.localizedName, hasNotch: screen.safeAreaInsets.top > 0) }
        }
    }

    /// Tela onde o Nimbo deve ficar. Se a tela escolhida não estiver conectada, usa o automático.
    static var target: NSScreen? { screen(for: choice) }

    static func screen(for choice: String) -> NSScreen? {
        switch choice {
        case automatic: break
        case primary: if let first = NSScreen.screens.first { return first }
        case followPointer:
            if let followedID, let match = NSScreen.screens.first(where: { identifier(of: $0) == followedID }) { return match }
            if let pointer = pointerScreen { return pointer }
        default: if let match = NSScreen.screens.first(where: { identifier(of: $0) == choice }) { return match }
        }
        return NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first ?? NSScreen.main
    }

    /// Tela onde o cursor está agora.
    static var pointerScreen: NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
    }

    static func identifier(of screen: NSScreen) -> String? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String?
    }
}
