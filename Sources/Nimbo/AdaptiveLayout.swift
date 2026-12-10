import AppKit
import SwiftUI

/// Tamanho exato da área da página no painel aberto. Nada no painel rola: cada página lê este
/// tamanho e escolhe o que mostrar para caber.
private struct NotchPageSizeKey: EnvironmentKey {
    static let defaultValue = CGSize(width: 432, height: 186)
}

extension EnvironmentValues {
    var notchPageSize: CGSize {
        get { self[NotchPageSizeKey.self] }
        set { self[NotchPageSizeKey.self] = newValue }
    }
}

/// Editor de texto simples, sem barra de rolagem. O `TextEditor` do SwiftUI embrulha uma
/// `NSScrollView` cuja barra aparece quando o texto passa da altura; aqui ela nunca aparece
/// (o texto continua rolando pelo trackpad e acompanha o cursor).
struct NimboTextEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat = 12
    var accessibilityLabel: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.verticalScrollElasticity = .none
        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.textColor = .white
        textView.insertionPointColor = .white
        textView.font = Self.font(fontSize)
        textView.textContainerInset = NSSize(width: 0, height: 1)
        textView.string = text
        textView.setAccessibilityLabel(accessibilityLabel)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.text = $text
        scrollView.hasVerticalScroller = false
        guard let textView = scrollView.documentView as? NSTextView else { return }
        // Durante a composição (acentos, IME) o texto marcado ainda não chegou à ligação.
        if textView.string != text, !textView.hasMarkedText() { textView.string = text }
        if textView.font?.pointSize != fontSize { textView.font = Self.font(fontSize) }
        textView.setAccessibilityLabel(accessibilityLabel)
    }

    /// A fonte arredondada do sistema, como o resto da notch.
    private static func font(_ size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text.wrappedValue = textView.string
        }
    }
}
