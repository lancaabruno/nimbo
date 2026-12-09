import SwiftUI
import NimboCore

/// Ordem e visibilidade das abas: setas para mover, chave para mostrar. Usado nos Ajustes e nas
/// boas-vindas.
struct TabArrangementEditor: View {
    var model: AppModel
    /// Linhas mais compactas dentro do cartão das boas-vindas.
    var dense = false

    var body: some View {
        let tabs = model.orderedTabs
        VStack(spacing: dense ? 2 : 6) {
            ForEach(Array(tabs.enumerated()), id: \.element) { index, tab in
                row(tab, index: index, count: tabs.count)
                if dense, index < tabs.count - 1 { Divider().opacity(0.5) }
            }
        }
        .animation(.spring(duration: 0.3, bounce: 0.1), value: tabs)
    }

    private func row(_ tab: NotchTab, index: Int, count: Int) -> some View {
        let visible = !model.preferences.hiddenTabs.contains(tab.rawValue)
        return HStack(spacing: 10) {
            Label(tab.title, systemImage: tab.symbol)
                .opacity(visible ? 1 : 0.45)
            Spacer(minLength: 8)
            arrow("chevron.up", enabled: index > 0,
                  label: L10n.t("Mover \(tab.title) para cima", "Move \(tab.title) up")) { model.moveTab(tab, by: -1) }
            arrow("chevron.down", enabled: index < count - 1,
                  label: L10n.t("Mover \(tab.title) para baixo", "Move \(tab.title) down")) { model.moveTab(tab, by: 1) }
            Toggle(isOn: Binding(get: { visible }, set: { model.setTab(tab, visible: $0) })) { EmptyView() }
                .toggleStyle(.switch).controlSize(.small).labelsHidden()
                .disabled(model.visibleTabs == [tab])
                .accessibilityLabel(L10n.t("Mostrar \(tab.title)", "Show \(tab.title)"))
        }
        .padding(.vertical, dense ? 3 : 0)
    }

    private func arrow(_ symbol: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).frame(width: 22, height: 20)
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .help(label)
    }
}

/// Alça no canto inferior do painel aberto: arrastar muda largura e altura juntas.
struct ResizeCorner: View {
    var model: AppModel
    /// +1 no canto direito, -1 no esquerdo.
    var horizontalSign: Double
    @State private var hovering = false

    var body: some View {
        ZStack {
            CornerArc()
                .stroke(Color.white.opacity(hovering || model.isResizing ? 0.7 : 0.28),
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .frame(width: 12, height: 12)
                .scaleEffect(x: horizontalSign, y: 1)
        }
        .frame(width: 26, height: 26)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .modifier(ResizeCursor(trailing: horizontalSign > 0))
        .gesture(DragGesture(minimumDistance: 1)
            .onChanged { _ in model.resize(to: NSEvent.mouseLocation, horizontalSign: horizontalSign) }
            .onEnded { _ in model.endResize() })
        .help(L10n.t("Arraste para mudar o tamanho do painel", "Drag to resize the panel"))
        .accessibilityLabel(L10n.t("Redimensionar painel", "Resize panel"))
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

/// Um quarto de arco acompanhando a curva do canto inferior direito.
private struct CornerArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}

private struct ResizeCursor: ViewModifier {
    var trailing: Bool
    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.pointerStyle(.frameResize(position: trailing ? .bottomTrailing : .bottomLeading))
        } else {
            content
        }
    }
}
