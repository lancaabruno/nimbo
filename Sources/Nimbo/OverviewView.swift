import NimboCore
import SwiftUI

/// Resumo: widgets numa grade de 4 colunas que sempre preenche a página, sem rolar. Arraste um
/// widget para mudar de lugar (os outros abrem espaço) e o canto de baixo para mudar o tamanho,
/// que encaixa na grade. Clique abre a aba completa; as notas se editam ali mesmo. O botão
/// direito tem tamanhos prontos, remover, adicionar e o layout padrão.
struct OverviewView: View {
    @Bindable var model: AppModel
    var compact = false
    @Environment(\.notchPageSize) private var pageSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Cópia sendo arrumada (arrasto ou redimensionamento); salva ao soltar.
    @State private var working: [OverviewWidget]?
    @State private var drag: WidgetDrag?
    @State private var resize: WidgetResize?
    @State private var hovered: OverviewWidgetKind?

    private struct WidgetDrag {
        let kind: OverviewWidgetKind
        /// Onde o mouse pegou o widget, em relação ao canto dele.
        let grab: CGSize
        var origin: CGPoint
        /// Último lugar trocado, para não ficar indo e voltando enquanto o mouse está em cima.
        var target: DropTarget?
    }

    private enum DropTarget: Equatable { case widget(OverviewWidgetKind), end }

    private struct WidgetResize {
        let kind: OverviewWidgetKind
        let startSize: CGSize
        let cell: CGSize
    }

    static let gridSpace = "nimbo.overviewGrid"
    private var spacing: CGFloat { compact ? 8 : 10 }
    private var widgets: [OverviewWidget] { working ?? model.preferences.overviewWidgets }
    private var maxRows: Int { OverviewGrid.maxRows(forHeight: pageSize.height, spacing: spacing) }
    private var isArranging: Bool { drag != nil || resize != nil }
    private var spring: Animation? { reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.82) }

    var body: some View {
        let widgets = self.widgets
        let layout = OverviewGrid.pack(widgets)
        let frames = layout.frames(in: pageSize, spacing: spacing)
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .contextMenu { addMenu; resetButton }
            if isArranging { emptyCells(layout) }
            ForEach(widgets) { widget in
                if let frame = frames[widget.kind] { tile(widget, frame: frame, layout: layout) }
            }
            if widgets.isEmpty { emptyState }
        }
        .frame(width: pageSize.width, height: pageSize.height, alignment: .topLeading)
        .coordinateSpace(.named(Self.gridSpace))
        .animation(spring, value: widgets)
        .onAppear {
            publish(frames)
            model.music.setVisible(true)
        }
        .onChange(of: frames) { _, new in publish(new) }
        .onDisappear {
            model.music.setVisible(false)
            if isArranging { finish() }
        }
    }

    /// Onde cada widget está, para a aba crescer a partir dele e voltar para ele.
    private func publish(_ frames: [OverviewWidgetKind: CGRect]) {
        model.overviewSize = pageSize
        model.overviewWidgetFrames = Dictionary(uniqueKeysWithValues: frames.map { ($0.key.tab, $0.value) })
    }

    // MARK: Widget

    private func tile(_ widget: OverviewWidget, frame: CGRect, layout: OverviewGridLayout) -> some View {
        let kind = widget.kind
        let dragged = drag?.kind == kind
        let origin = dragged ? drag?.origin ?? frame.origin : frame.origin
        return WidgetFrame(kind: kind, size: frame.size) { content(kind, size: $0) }
            .overlay(alignment: .bottomTrailing) {
                if (hovered == kind && drag == nil) || resize?.kind == kind {
                    WidgetResizeHandle(active: resize?.kind == kind)
                        .gesture(resizeGesture(widget, frame: frame, layout: layout))
                        .transition(.opacity)
                }
            }
            .scaleEffect(dragged ? 1.04 : 1)
            .shadow(color: .black.opacity(dragged ? 0.55 : 0), radius: dragged ? 14 : 0, y: dragged ? 6 : 0)
            .offset(x: origin.x, y: origin.y)
            .zIndex(dragged ? 2 : resize?.kind == kind ? 1 : 0)
            .onHover { inside in
                if inside { hovered = kind } else if hovered == kind { hovered = nil }
            }
            .onTapGesture { if drag == nil && resize == nil { open(kind) } }
            .gesture(moveGesture(kind, frame: frame))
            .contextMenu { widgetMenu(widget) }
            .help(kind == .notes ? "" : L10n.t("Abrir \(kind.title) · arraste para mover", "Open \(kind.title) · drag to move"))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(kind.title)
            .accessibilityHint(L10n.t("Widget de \(widget.span.title.lowercased())", "\(widget.span.title) widget"))
            .modifier(WidgetAccessibilityActions(actions: accessibilityActions(for: widget)))
    }

    @ViewBuilder private func content(_ kind: OverviewWidgetKind, size: CGSize) -> some View {
        switch kind {
        case .weather: WeatherWidget(weather: model.weather, size: size)
        case .calendar: CalendarWidget(service: model.calendar, size: size)
        case .agents: AgentsWidget(model: model, size: size)
        case .music: MusicWidget(music: model.music, size: size)
        case .notes: NotesWidget(model: model, size: size)
        case .focus: FocusWidget(timer: model.focus, size: size)
        }
    }

    // MARK: Mover

    /// Clique abre a aba; o arrasto só começa depois de 5 pt, e aí o widget sai do lugar e segue
    /// o mouse. Botões dentro do widget (play, Entrar, Conectar) continuam com o clique deles, e o
    /// texto das notas também.
    private func moveGesture(_ kind: OverviewWidgetKind, frame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named(Self.gridSpace))
            .onChanged { value in
                guard resize == nil else { return }
                if drag == nil {
                    working = widgets
                    model.beginArranging()
                    drag = WidgetDrag(kind: kind,
                                      grab: CGSize(width: value.startLocation.x - frame.minX,
                                                   height: value.startLocation.y - frame.minY),
                                      origin: frame.origin)
                }
                follow(value.location, size: frame.size)
            }
            .onEnded { _ in
                guard drag != nil else { return }
                withAnimation(spring) { finish() }
            }
    }

    /// O widget segue o mouse (sem sair da grade); passar por cima de outro toma o lugar dele.
    private func follow(_ pointer: CGPoint, size: CGSize) {
        guard var current = drag, let arranged = working else { return }
        current.origin = CGPoint(
            x: min(max(pointer.x - current.grab.width, -8), pageSize.width - size.width + 8),
            y: min(max(pointer.y - current.grab.height, -8), pageSize.height - size.height + 8))
        let layout = OverviewGrid.pack(arranged)
        let frames = layout.frames(in: pageSize, spacing: spacing)
        let over = frames.first { $0.key != current.kind && $0.value.contains(pointer) }?.key
        let target: DropTarget?
        if let over {
            target = .widget(over)
        } else if frames[current.kind]?.contains(pointer) != true, isEmptyCell(at: pointer, in: layout) {
            target = .end
        } else {
            target = nil
        }
        if target != current.target {
            current.target = target
            let next: [OverviewWidget]?
            switch target {
            case .widget(let other): next = OverviewGrid.moving(current.kind, before: other, in: arranged, maxRows: maxRows)
            case .end: next = arranged.last?.kind == current.kind
                ? nil : OverviewGrid.moving(current.kind, before: nil, in: arranged, maxRows: maxRows)
            case nil: next = nil
            }
            if let next { working = next }
        }
        drag = current
    }

    private func isEmptyCell(at point: CGPoint, in layout: OverviewGridLayout) -> Bool {
        let cell = layout.cellSize(in: pageSize, spacing: spacing)
        let column = Int(point.x / (cell.width + spacing)), row = Int(point.y / (cell.height + spacing))
        return layout.emptyCells.contains { $0.column == column && $0.row == row }
    }

    // MARK: Redimensionar

    /// O canto acompanha o mouse em passos da grade: cada célula a mais é uma coluna ou linha.
    private func resizeGesture(_ widget: OverviewWidget, frame: CGRect, layout: OverviewGridLayout) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.gridSpace))
            .onChanged { value in
                if resize == nil {
                    working = widgets
                    model.beginArranging()
                    resize = WidgetResize(kind: widget.kind, startSize: frame.size,
                                          cell: layout.cellSize(in: pageSize, spacing: spacing))
                }
                guard let resize, let arranged = working else { return }
                let columns = ((resize.startSize.width + value.translation.width + spacing) / (resize.cell.width + spacing)).rounded()
                let rows = ((resize.startSize.height + value.translation.height + spacing) / (resize.cell.height + spacing)).rounded()
                let span = OverviewGrid.clamp(WidgetSpan(columns: Int(columns), rows: Int(rows)), maxRows: maxRows)
                if let next = OverviewGrid.resizing(resize.kind, to: span, in: arranged, maxRows: maxRows) {
                    working = next
                }
            }
            .onEnded { _ in withAnimation(spring) { finish() } }
    }

    /// Salva o que foi arrumado e devolve o painel ao normal.
    private func finish() {
        if let working, working != model.preferences.overviewWidgets { model.preferences.overviewWidgets = working }
        working = nil
        drag = nil
        resize = nil
        model.endArranging()
    }

    // MARK: Ações

    private func open(_ kind: OverviewWidgetKind) {
        guard kind != .notes else { return }
        let frame = model.overviewWidgetFrames[kind.tab]
        let size = model.overviewSize
        let anchor = frame.map { UnitPoint(x: $0.midX / max(1, size.width), y: $0.midY / max(1, size.height)) } ?? .center
        model.select(kind.tab, zoomFrom: frame, anchor: anchor)
    }

    private func apply(_ next: [OverviewWidget]?) {
        guard let next else { return }
        withAnimation(spring) { model.preferences.overviewWidgets = next }
    }

    private func setSpan(_ kind: OverviewWidgetKind, _ span: WidgetSpan) {
        apply(OverviewGrid.resizing(kind, to: span, in: widgets, maxRows: maxRows))
    }

    private func move(_ kind: OverviewWidgetKind, by offset: Int) {
        guard let index = widgets.firstIndex(where: { $0.kind == kind }),
              widgets.indices.contains(index + offset) else { return }
        apply(OverviewGrid.moving(kind, before: widgets[index + offset].kind, in: widgets, maxRows: maxRows))
    }

    private func remove(_ kind: OverviewWidgetKind) {
        apply(OverviewGrid.removing(kind, from: widgets))
    }

    private func add(_ kind: OverviewWidgetKind) {
        apply(OverviewGrid.adding(kind, to: widgets, maxRows: maxRows))
    }

    private var hiddenKinds: [OverviewWidgetKind] {
        OverviewWidgetKind.allCases.filter { kind in !widgets.contains { $0.kind == kind } }
    }

    // MARK: Menus

    @ViewBuilder private func widgetMenu(_ widget: OverviewWidget) -> some View {
        if widget.kind != .notes {
            Button(L10n.t("Abrir \(widget.kind.title)", "Open \(widget.kind.title)")) { open(widget.kind) }
        }
        Menu(L10n.t("Tamanho", "Size")) {
            ForEach(WidgetSpan.presets, id: \.self) { span in
                let current = widget.span == span
                Button { setSpan(widget.kind, span) } label: {
                    let title = "\(span.title) (\(span.columns) × \(span.rows))"
                    if current { Label(title, systemImage: "checkmark") } else { Text(title) }
                }
                .disabled(!current && OverviewGrid.resizing(widget.kind, to: span, in: widgets, maxRows: maxRows) == nil)
            }
        }
        Button(L10n.t("Remover widget", "Remove Widget")) { remove(widget.kind) }
        Divider()
        addMenu
        resetButton
    }

    @ViewBuilder private var addMenu: some View {
        if !hiddenKinds.isEmpty {
            Menu(L10n.t("Adicionar widget", "Add Widget")) {
                ForEach(hiddenKinds) { kind in
                    Button { add(kind) } label: { Label(kind.title, systemImage: kind.symbol) }
                }
            }
        }
    }

    private var resetButton: some View {
        Button(L10n.t("Restaurar layout padrão", "Reset Layout")) { apply(OverviewGrid.defaultWidgets) }
            .disabled(widgets == OverviewGrid.defaultWidgets)
    }

    private func accessibilityActions(for widget: OverviewWidget) -> [(String, () -> Void)] {
        let kind = widget.kind
        var actions: [(String, () -> Void)] = []
        if kind != .notes { actions.append((L10n.t("Abrir", "Open"), { open(kind) })) }
        actions.append((L10n.t("Mover para antes", "Move earlier"), { move(kind, by: -1) }))
        actions.append((L10n.t("Mover para depois", "Move later"), { move(kind, by: 1) }))
        let presets = WidgetSpan.presets
        if let index = presets.firstIndex(of: widget.span) {
            if index + 1 < presets.count {
                actions.append((L10n.t("Aumentar", "Make bigger"), { setSpan(kind, presets[index + 1]) }))
            }
            if index > 0 {
                actions.append((L10n.t("Diminuir", "Make smaller"), { setSpan(kind, presets[index - 1]) }))
            }
        }
        actions.append((L10n.t("Remover widget", "Remove widget"), { remove(kind) }))
        return actions
    }

    // MARK: Vazio

    /// Enquanto arruma, as células livres aparecem como lugares para soltar.
    private func emptyCells(_ layout: OverviewGridLayout) -> some View {
        let cell = layout.cellSize(in: pageSize, spacing: spacing)
        return ForEach(Array(layout.emptyCells.enumerated()), id: \.offset) { _, slot in
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(width: cell.width, height: cell.height)
                .offset(x: CGFloat(slot.column) * (cell.width + spacing), y: CGFloat(slot.row) * (cell.height + spacing))
                .allowsHitTesting(false)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.grid.2x2").font(.system(size: 22, weight: .light)).foregroundStyle(Palette.accent)
            Text(L10n.t("Nenhum widget no Resumo", "No widgets in the Overview")).font(.system(size: 12, weight: .medium))
            Menu {
                ForEach(OverviewWidgetKind.allCases) { kind in
                    Button { add(kind) } label: { Label(kind.title, systemImage: kind.symbol) }
                }
                Divider()
                resetButton
            } label: {
                Text(L10n.t("Adicionar widget", "Add Widget")).font(.system(size: 11, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .frame(width: pageSize.width, height: pageSize.height)
    }
}

/// Canto de redimensionar do widget: um quarto de arco, como o do painel.
private struct WidgetResizeHandle: View {
    let active: Bool
    @State private var hovering = false

    var body: some View {
        CornerArc()
            .stroke(Color.white.opacity(active || hovering ? 0.75 : 0.35), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            .frame(width: 10, height: 10)
            .padding(7)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .modifier(ResizeCursor(trailing: true))
            .help(L10n.t("Arraste para mudar o tamanho", "Drag to resize"))
            .accessibilityHidden(true)
    }
}

/// Ações nomeadas do VoiceOver para mover, redimensionar e remover sem arrastar.
private struct WidgetAccessibilityActions: ViewModifier {
    let actions: [(String, () -> Void)]

    func body(content: Content) -> some View {
        content.accessibilityActions {
            ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                Button(action.0, action: action.1)
            }
        }
    }
}
