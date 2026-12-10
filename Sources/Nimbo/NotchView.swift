import SwiftUI
import UniformTypeIdentifiers
import NimboCore
import NimboMixer

struct NotchShape: Shape {
    var style: NotchStyle = .notch
    /// Revelação do painel (0 recolhida, 1 aberta); a ilha deixa de ser cápsula conforme abre.
    var progress: Double = 0

    func path(in rect: CGRect) -> Path {
        if style == .island {
            // Cápsula recolhida; aberta, os cantos contínuos das janelas do macOS.
            let radius = NotchStyle.islandCornerRadius(width: rect.width, height: rect.height, progress: progress)
            return Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        }
        // Corpo com os cantos de baixo iguais aos das janelas do macOS (contínuos), e os ombros
        // côncavos no topo, que unem a silhueta à borda da tela.
        let shoulder: CGFloat = 10
        let w = rect.width, h = rect.height
        let radius = NotchStyle.notchCornerRadius(height: h)
        let body = UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
            .path(in: CGRect(x: shoulder, y: 0, width: max(0, w - shoulder * 2), height: h))
        var shoulders = Path()
        shoulders.move(to: .zero)
        shoulders.addLine(to: CGPoint(x: shoulder + 1, y: 0))
        shoulders.addLine(to: CGPoint(x: shoulder + 1, y: shoulder))
        shoulders.addLine(to: CGPoint(x: shoulder, y: shoulder))
        shoulders.addQuadCurve(to: .zero, control: CGPoint(x: shoulder, y: 0))
        shoulders.closeSubpath()
        shoulders.move(to: CGPoint(x: w, y: 0))
        shoulders.addQuadCurve(to: CGPoint(x: w - shoulder, y: shoulder), control: CGPoint(x: w - shoulder, y: 0))
        shoulders.addLine(to: CGPoint(x: w - shoulder - 1, y: shoulder))
        shoulders.addLine(to: CGPoint(x: w - shoulder - 1, y: 0))
        shoulders.closeSubpath()
        return body.union(shoulders)
    }
}

struct NotchView: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Namespace private var tabNamespace

    private var style: NotchStyle { model.appearance.notchStyle }
    private var shape: NotchShape { NotchShape(style: style, progress: model.revealProgress) }
    private var surfaceOpacity: Double { reduceTransparency ? 1 : model.backgroundOpacity }
    private var compact: Bool { model.geometry.expandedWidth < 520 }
    /// Área exata da página. Nada no painel rola: cada página recebe este tamanho e escolhe o
    /// que mostrar para caber (ver `notchPageSize`).
    private var pageSize: CGSize {
        CGSize(width: max(1, model.geometry.expandedWidth - 48), height: max(1, model.geometry.bodyHeight - 100))
    }

    @ViewBuilder private var page: some View {
        switch model.tab {
        case .focus: FocusView(timer: model.focus, power: model.power, compact: compact)
        case .weather: WeatherView(weather: model.weather, compact: compact)
        case .calendar: CalendarView(service: model.calendar, openSettings: { model.openSettings?(.calendar) })
        case .music: MusicView(music: model.music)
        case .overview: OverviewView(model: model, compact: compact)
        case .volume: MixerView(model: model.mixer)
        case .agents: AgentsView(agents: model.agents, compact: compact,
                                 openSettings: { model.openSettings?(.agents) })
        case .files: ShelfView(shelf: model.shelf)
        case .notes: NotesView(text: $model.note)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if (model.isExpanded || model.isAnimating) && model.isNimbus {
                nimbus
            } else if model.isExpanded || model.isAnimating {
                VStack(spacing: 10) {
                    tabs
                    ZStack(alignment: .topLeading) {
                        page
                            .frame(width: pageSize.width, height: pageSize.height, alignment: .topLeading)
                            .id(model.tab)
                            .transition(model.tabTransition.transition(reduceMotion: reduceMotion))
                    }
                    .frame(width: pageSize.width, height: pageSize.height, alignment: .topLeading)
                    .coordinateSpace(.named(tabPageSpace))
                    .clipped()
                    .environment(\.notchPageSize, pageSize)
                    // Espaço para as alças de redimensionar nos cantos.
                    footer.padding(.horizontal, 12)
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 14)
                .frame(width: model.geometry.expandedWidth, height: model.geometry.bodyHeight, alignment: .top)
                .opacity(min(1, max(0, (model.revealProgress - 0.12) / 0.65)))
                .allowsHitTesting(model.isExpanded && model.revealProgress > 0.75)
                .accessibilityHidden(!model.isExpanded)
            }
        }
        // Trocar o idioma redesenha o conteúdo: os textos vêm de L10n, que o SwiftUI não observa.
        .id(model.preferences.language)
        .environment(\.locale, model.preferences.language.locale)
        .frame(width: model.presentationWidth, height: model.presentationHeight, alignment: .top)
        .background(shape.fill(.black.opacity(surfaceOpacity)))
        .background { glassSurface }
        .clipShape(shape)
        .overlay(shape.stroke(model.isDropTargeted ? Palette.accent : .clear, lineWidth: 1))
        .overlay(alignment: .bottom) { resizeCorners }
        .contentShape(shape)
        .environment(\.panelSurfaceOpacity, surfaceOpacity)
        // Nenhuma barra de rolagem no Nimbo: listas longas (apps no Volume, arquivos, sessões)
        // ainda rolam pelo trackpad, mas sem barra.
        .scrollIndicators(.never)
        .opacity(model.visibility)
        .foregroundStyle(.white)
        .font(.system(size: 12, design: .rounded))
        .preferredColorScheme(.dark)
        // A ilha flutua abaixo do topo. O vão continua sensível ao mouse, para encostar no topo
        // da tela abrir o Nimbo como na notch.
        .padding(.top, model.appearance.hoverBand)
        .contentShape(style == .island ? AnyShape(Rectangle()) : AnyShape(shape))
        .onHover { if !model.isFullscreen { model.hover($0) } }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $model.isDropTargeted) { providers in
            model.tab = .files
            model.expand()
            return model.shelf.receive(providers)
        }
        .onChange(of: model.isDropTargeted) { _, targeted in
            if targeted { model.tab = .files; model.expand() }
        }
        // O conteúdo ao vivo entra e sai: a notch recolhida acompanha a largura com a mesma mola.
        .onChange(of: model.collapsedWidth) { _, _ in model.activityWidthChanged() }
        .onChange(of: model.collapsedHeight) { _, _ in model.activityWidthChanged() }
        .onExitCommand { model.collapse(force: true) }
        // A janela muda de tamanho antes de o SwiftUI aplicar o novo tamanho; centralizado, o conteúdo
        // antigo descia e deixava uma faixa vazia no topo durante a animação. Preso ao topo, não desce.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Alças nos dois cantos de baixo do painel aberto, dentro da curva da notch.
    @ViewBuilder private var resizeCorners: some View {
        if model.isExpanded, !model.isNimbus, model.revealProgress > 0.9 || model.isResizing {
            HStack {
                ResizeCorner(model: model, horizontalSign: -1)
                Spacer()
                ResizeCorner(model: model, horizontalSign: 1)
            }
            // Na notch as alças desviam dos ombros; na ilha ficam junto da borda.
            .padding(.horizontal, style == .island ? 3 : 13)
            .padding(.bottom, 3)
            .transition(.opacity)
        }
    }

    /// Liquid Glass sob o preto, que vira tinta conforme a opacidade escolhida. Aparece junto com
    /// a abertura: a notch recolhida continua preta, colada à câmera.
    @ViewBuilder private var glassSurface: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *), model.appearance.expandedGlass, !reduceTransparency, model.revealProgress > 0.01 {
            Color.clear
                .glassEffect(.regular, in: shape)
                .opacity(model.revealProgress)
        }
        #endif
    }

    /// Nimbus: só a caixa da decisão do agente, medida para a notch crescer na medida certa.
    private var nimbus: some View {
        let padding = AppModel.nimbusPadding
        let width = model.nimbusWidth - padding.horizontal * 2
        return ScrollView(.vertical) {
            Group {
                if let request = model.indicators.airDrop.request {
                    AirDropCard(request: request, monitor: model.indicators.airDrop)
                } else {
                    DecisionCard(agents: model.agents)
                }
            }
                .frame(width: width)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.setNimbusContentHeight($0) }
        }
        .scrollIndicators(.never)
        .frame(width: width, height: min(model.nimbusContentHeight, model.nimbusMaxContentHeight))
        .padding(.top, padding.top)
        .padding(.bottom, padding.bottom)
        .frame(width: model.presentationWidth, height: max(0, model.presentationHeight - model.geometry.headerHeight),
               alignment: .top)
        .clipped()
        .opacity(min(1, max(0, (model.revealProgress - 0.2) / 0.6)))
        .allowsHitTesting(model.isExpanded && model.revealProgress > 0.75)
        .accessibilityHidden(!model.isExpanded)
    }

    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                activityGlyph
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.setIslandContent(leading: $0) }
                mascotBesideActivity
                Text(model.isNimbus ? "nimbus" : "nimbo").font(.system(size: 14, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .frame(width: (model.isNimbus ? 54 : 44) * model.revealProgress, alignment: .leading)
                    .opacity(model.revealProgress).clipped()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: model.geometry.cameraWidth)
            // Alinhado aos minutos (e às trocas do revezamento), para o relógio virar na hora certa.
            TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0), by: idleRefreshInterval)) { context in
                HStack(spacing: 6) {
                    activityDetail
                    statusSymbols
                    trailingContent(at: context.date)
                }
                // Na ilha, o tamanho natural do conteúdo (sem cortar) define a largura recolhida.
                .fixedSize(horizontal: style == .island, vertical: false)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { model.setIslandContent(trailing: $0) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.t("Bateria: \(model.power.label)\(model.power.isCharging ? ", carregando" : "")", "Battery: \(model.power.label)\(model.power.isCharging ? ", charging" : "")"))
        }
        .padding(.horizontal, (style == .island ? NotchGeometry.islandHorizontalPadding : 22) + 8 * model.revealProgress)
        .frame(width: model.presentationWidth)
        .frame(height: model.headerRowHeight)
        .contentShape(Rectangle())
        .onTapGesture { tapHeader() }
        .help(model.isNimbus ? L10n.t("Abrir o painel completo", "Open the full panel") : "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headerLabel)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tapHeader() }
    }

    /// O cabeçalho é um só elemento para o VoiceOver: Nimbo, o conteúdo ao vivo e a bateria.
    private var headerLabel: String {
        let activity = model.frontActivity
        let live = activity?.kind == .agent ? nil : activity?.accessibilityLabel
        let battery = L10n.t("bateria \(model.power.label)", "battery \(model.power.label)")
        let now = Date()
        let idle = isCollapsedLook ? model.collapsedItem(at: now)
            .flatMap { CollapsedItemView.accessibilityLabel(for: $0, at: now, model: model) } : nil
        return ["Nimbo", live, idle, battery].compactMap { $0 }.joined(separator: ", ")
    }

    /// Com o painel aberto há espaço para os dois: o conteúdo ao vivo e o mascote, que aparece
    /// junto com a revelação. Recolhida, a notch mostra só quem está na frente.
    @ViewBuilder private var mascotBesideActivity: some View {
        // Fora da hierarquia enquanto recolhida: um filho de largura zero ainda gastaria o
        // espaçamento da pilha, e a borda recolhida não tem esse espaço de sobra.
        if let activity = model.frontActivity, activity.kind != .agent, model.revealProgress > 0.01,
           model.agents.preferences.isEnabled, model.agents.preferences.mascotInNotch {
            headerIcon
                .frame(width: 22 * model.revealProgress)
                .opacity(model.revealProgress).clipped()
        }
    }

    /// À esquerda da câmera: a capa, o ícone da atividade ou o mascote, nessa ordem de prioridade.
    @ViewBuilder private var activityGlyph: some View {
        if let activity = model.frontActivity, activity.kind != .agent {
            if activity.kind == .music, let artwork = model.music.artwork {
                Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .accessibilityHidden(true)
            } else {
                Image(systemName: activity.symbol).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.accent).frame(width: 22, height: 22)
                    .accessibilityHidden(true)
            }
        } else {
            headerIcon
        }
    }

    /// À direita da câmera, antes da bateria: o tempo que falta, a carga ou a onda da música.
    @ViewBuilder private var activityDetail: some View {
        if let activity = model.frontActivity {
            if activity.kind == .music {
                musicWave
            } else if let level = activity.level {
                LevelBar(level: level).accessibilityHidden(true)
            } else if let detail = activity.detail, activity.kind.isSystemIndicator {
                Text(detail).font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white).lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: activity.collapsedExtraWidth / 2 - 4, alignment: .trailing)
                    .accessibilityHidden(true)
            } else if let detail = activity.detail {
                Text(detail).font(.system(size: 11, weight: .medium)).monospacedDigit()
                    .foregroundStyle(Palette.accent).fixedSize().accessibilityHidden(true)
            }
        }
    }

    private var isCollapsedLook: Bool { model.revealProgress < 0.5 }

    private var idleRefreshInterval: Double {
        model.preferences.collapsedDisplay == .cycle ? model.preferences.collapsedCycleInterval : 60
    }

    /// Ponta direita: aberta, sempre a bateria. Recolhida, o item escolhido em Ajustes, ou a
    /// bateria ao lado do conteúdo ao vivo se ela é a escolhida.
    @ViewBuilder private func trailingContent(at date: Date) -> some View {
        if !isCollapsedLook || (model.isLive && model.batteryBesideLiveActivity) {
            battery
        } else if !model.isLive, let item = model.collapsedItem(at: date) {
            // No revezamento, o item da vez sobe e sai por cima enquanto o próximo entra por baixo.
            // A animação fica no contêiner, que permanece: é ele que vê o item trocar.
            ZStack {
                Group {
                    if item == .battery { battery } else { CollapsedItemView(item: item, date: date, model: model) }
                }
                .id(item)
                .transition(cycleTransition)
            }
            .clipped()
            .animation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(duration: 0.45, bounce: 0.15), value: item)
        }
    }

    /// Sobe para sair e entra de baixo; com Reduzir Movimento, só esmaece.
    private var cycleTransition: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                              removal: .move(edge: .top).combined(with: .opacity))
    }

    private var battery: some View {
        HStack(spacing: 6) {
            Text(model.power.label).font(.system(size: 11, weight: .medium)).monospacedDigit()
                .frame(width: 30 * model.revealProgress, alignment: .trailing)
                .opacity(model.revealProgress).clipped()
            HStack(spacing: 2) {
                if model.power.isCharging {
                    Image(systemName: "bolt.fill").font(.system(size: 9, weight: .bold))
                }
                Image(systemName: model.power.symbol).font(.system(size: 16))
            }
            .foregroundStyle(model.power.percentage.map { $0 < 20 } == true ? .orange : Palette.accent)
        }
    }

    /// Foco do macOS e espelhamento ligados: ficam antes da bateria, no lugar dos itens que o
    /// Nimbo escondeu da barra de menus.
    @ViewBuilder private var statusSymbols: some View {
        ForEach(model.statusSymbols(collapsed: isCollapsedLook), id: \.symbol) { item in
            Image(systemName: item.symbol).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: AppModel.statusSymbolWidth - 6)
                .help(item.label)
                .accessibilityLabel(item.label)
        }
    }

    /// A onda só informa o estado real: pulsa tocando e para em pausa. Parada também quando
    /// ninguém pode ver (tela cheia, tela apagada) ou com Reduzir Movimento.
    private var musicWave: some View {
        let playing = model.music.nowPlaying != nil && !reduceMotion
            && model.visibility > 0.01 && !model.displaysAsleep
        return Image(systemName: "waveform").font(.system(size: 13, weight: .medium))
            .foregroundStyle(Palette.accent)
            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: playing)
            .accessibilityHidden(true)
    }

    /// No Nimbus o topo abre o painel completo; nos outros estados, abre ou fecha.
    private func tapHeader() {
        if model.isNimbus && model.isExpanded { model.openFullPanel() }
        else if model.isExpanded { model.collapse(force: true) }
        else { model.expand() }
    }

    /// O mascote ocupa o lugar do ícone e fica visível mesmo com a notch recolhida.
    /// O ciclo de cada humor é desenhado uma vez e tocado pelo Core Animation (ver NotchMascot).
    @ViewBuilder private var headerIcon: some View {
        let agents = model.agents
        if agents.preferences.isEnabled, agents.preferences.mascotInNotch {
            // Parado quando ninguém pode ver: notch escondida (tela cheia) ou tela apagada.
            NotchMascot(mood: agents.mood, size: 22,
                        animated: agents.preferences.animateInNotch && !reduceMotion
                            && model.visibility > 0.01 && !model.displaysAsleep,
                        poked: agents.isPoked)
                .frame(width: 22, height: 22)
        } else {
            Image(systemName: model.focus.isRunning ? "circle.dotted.circle.fill" : "cloud.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.accent)
        }
    }

    private var tabs: some View {
        let style = TabBarStyle.choose(titles: model.visibleTabs.map(\.title), width: model.geometry.expandedWidth - 48)
        return HStack(spacing: 4) {
            ForEach(model.visibleTabs, id: \.self) { tab in
                Button { model.select(tab) } label: {
                    Group {
                        switch style {
                        case .labels: Label(tab.title, systemImage: tab.symbol)
                        case .titles: Text(tab.title).lineLimit(1)
                        case .icons: Image(systemName: tab.symbol)
                        }
                    }
                        .font(.system(size: style == .labels ? 12 : 11, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background {
                            // A seleção desliza de uma aba para a outra.
                            if model.tab == tab {
                                RoundedRectangle(cornerRadius: 9).fill(Color(white: 0.15).opacity(surfaceOpacity))
                                    .matchedGeometryEffect(id: "tabSelection", in: tabNamespace)
                            }
                        }
                        .foregroundStyle(model.tab == tab ? .white : Palette.muted)
                }
                .buttonStyle(.plain)
                .help(style == .icons ? tab.title : "")
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(model.tab == tab ? .isSelected : [])
            }
        }
        .padding(3)
        .panelCard(cornerRadius: 12)
        .animation(reduceMotion ? nil : AppModel.tabAnimation, value: model.tab)
    }

    private var footer: some View {
        HStack {
            if model.preferences.showTagline {
                Circle().fill(Palette.accent).frame(width: 4, height: 4)
                Text(L10n.t("Um pouco mais de espaço mental.", "A little more headspace.")).font(.system(size: 10)).foregroundStyle(Palette.muted)
            }
            Spacer()
            if model.agents.preferences.doNotDisturb {
                Image(systemName: "moon.fill").font(.system(size: 10)).foregroundStyle(Palette.accent)
                    .help(L10n.t("Não perturbe ativo", "Do Not Disturb on")).accessibilityLabel(L10n.t("Não perturbe ativo", "Do Not Disturb on"))
            }
            Button { model.openSettings?(.general) } label: {
                Image(systemName: "gearshape")
                    .foregroundStyle(Palette.muted)
                    .frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L10n.t("Ajustes do Nimbo", "Nimbo Settings"))
            .accessibilityLabel(L10n.t("Ajustes do Nimbo", "Nimbo Settings"))
            Button { model.togglePin() } label: {
                Image(systemName: model.isPinned ? "pin.fill" : "pin")
                    .foregroundStyle(model.isPinned ? Palette.accent : Palette.muted)
            }
            .buttonStyle(.plain)
            .help(model.isPinned ? L10n.t("Desafixar painel", "Unpin panel") : L10n.t("Manter painel aberto", "Keep panel open"))
            .accessibilityLabel(model.isPinned ? L10n.t("Desafixar painel", "Unpin panel") : L10n.t("Manter painel aberto", "Keep panel open"))
            Menu {
                Button(L10n.t("Fechar painel", "Close panel")) { model.collapse(force: true) }
                Button(model.agents.preferences.doNotDisturb ? L10n.t("Desligar Não perturbe", "Turn off Do Not Disturb") : L10n.t("Ligar Não perturbe", "Turn on Do Not Disturb")) {
                    model.agents.setDoNotDisturb(!model.agents.preferences.doNotDisturb)
                }
                Button(L10n.t("Ajustes…", "Settings…")) { model.openSettings?(.general) }
                Divider()
                Button(L10n.t("Sair do Nimbo", "Quit Nimbo")) { NSApp.terminate(nil) }
            } label: { Image(systemName: "ellipsis").foregroundStyle(Palette.muted) }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(L10n.t("Opções do Nimbo", "Nimbo options"))
        }
        .frame(height: 16)
    }
}

/// Como as abas cabem na barra: ícone e título, só o título ou só o ícone. Medido pelo título
/// mais longo, para todas usarem a mesma forma.
enum TabBarStyle: Equatable {
    case labels, titles, icons

    static func choose(titles: [String], width: CGFloat) -> TabBarStyle {
        guard !titles.isEmpty else { return .labels }
        let each = (width - 6 - CGFloat(titles.count - 1) * 4) / CGFloat(titles.count)
        func widest(_ size: CGFloat) -> CGFloat {
            let font = NSFont.systemFont(ofSize: size, weight: .medium)
            return titles.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        }
        if each >= widest(12) + 12 + 6 + 16 { return .labels }
        if each >= widest(11) + 10 { return .titles }
        return .icons
    }
}

struct FocusView: View {
    var timer: FocusTimer
    var power: PowerMonitor
    var compact = false
    @Environment(\.notchPageSize) private var size

    /// Altura que a coluna de duração pede, com e sem o rótulo "Duração".
    private var sideNeeds: (label: CGFloat, bare: CGFloat) { compact ? (125, 104) : (142, 117) }

    var body: some View {
        // Sem altura para tudo, a linha "Manter o Mac acordado" vira um botão na coluna da direita.
        let awakeRow = size.height >= 170
        let cards = size.height - (awakeRow ? 48 : 0)
        let padding: CGFloat = compact ? 12 : 16
        let timerSize = min(compact ? 40 : 48, max(28, (cards - padding * 2 - 36) / 1.2))
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: compact ? 8 : 16) {
                        Text(timer.display)
                            .font(.system(size: timerSize, weight: .light, design: .rounded)).monospacedDigit()
                            .tracking(-1).foregroundStyle(Palette.accent).lineLimit(1).minimumScaleFactor(0.6)
                            .accessibilityLabel(L10n.t("Tempo restante: \(timer.display)", "Time remaining: \(timer.display)"))
                        Spacer(minLength: 0)
                        Button { timer.toggle() } label: {
                            Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: compact ? 34 : 42, height: compact ? 34 : 42)
                                .foregroundStyle(.black)
                                .background(Palette.accent, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(timer.isRunning ? L10n.t("Pausar foco", "Pause focus") : L10n.t("Iniciar foco", "Start focus"))
                    }
                    Text(timer.statusText).font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
                    ProgressView(value: timer.progress).tint(Palette.accent).scaleEffect(x: 1, y: 0.6)
                }
                .padding(padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .panelCard(cornerRadius: 16)

                VStack(alignment: .leading, spacing: compact ? 8 : 11) {
                    if cards >= sideNeeds.label {
                        Text(L10n.t("Duração", "Duration")).font(.system(size: 11)).foregroundStyle(Palette.muted)
                    }
                    HStack(spacing: 4) {
                        ForEach([15, 25, 50], id: \.self) { minutes in
                            Button { timer.reset(minutes: minutes) } label: {
                                Text("\(minutes)").font(.system(size: 11, weight: .medium)).monospacedDigit()
                                    .frame(width: compact ? 26 : 32, height: compact ? 24 : 28)
                                    .background(Int(timer.session.duration / 60) == minutes ? Color(white: 0.18) : .clear,
                                                in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)
                            .disabled(timer.isRunning)
                            .help(L10n.t("Foco de \(minutes) minutos", "\(minutes)-minute focus"))
                            .accessibilityLabel(L10n.t("Foco de \(minutes) minutos", "\(minutes)-minute focus"))
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(timer.completedToday)").font(.system(size: 24, weight: .light)).foregroundStyle(Palette.accent)
                        Text(L10n.t("hoje", "today")).font(.system(size: 10)).foregroundStyle(Palette.muted)
                    }
                    HStack(spacing: 6) {
                        Button { timer.reset() } label: { Label(L10n.t("Reiniciar", "Reset"), systemImage: "arrow.counterclockwise").font(.system(size: 10)) }
                            .buttonStyle(.plain).foregroundStyle(Palette.muted)
                        if !awakeRow {
                            Spacer(minLength: 0)
                            Button { power.toggleAwake() } label: {
                                Image(systemName: power.keepingAwake ? "cup.and.saucer.fill" : "cup.and.saucer")
                                    .font(.system(size: 11)).foregroundStyle(power.keepingAwake ? Palette.accent : Palette.muted)
                            }
                            .buttonStyle(.plain)
                            .help(power.keepingAwake ? L10n.t("Mac acordado enquanto o Nimbo estiver aberto", "Mac stays awake while Nimbo is open")
                                                     : L10n.t("Manter o Mac acordado", "Keep the Mac awake"))
                            .accessibilityLabel(L10n.t("Manter o Mac acordado", "Keep the Mac awake"))
                            .accessibilityValue(power.keepingAwake ? L10n.t("ligado", "on") : L10n.t("desligado", "off"))
                        }
                    }
                }
                .padding(compact ? 12 : 14)
                .frame(width: compact ? 118 : 142, alignment: .leading)
                .frame(maxHeight: .infinity)
                .panelCard(cornerRadius: 16)
            }
            if awakeRow {
                HStack(spacing: 9) {
                    Image(systemName: power.keepingAwake ? "cup.and.saucer.fill" : "cup.and.saucer").foregroundStyle(Palette.accent)
                    Text(power.error ?? (power.keepingAwake ? L10n.t("Mac acordado enquanto o Nimbo estiver aberto", "Mac stays awake while Nimbo is open") : L10n.t("Manter o Mac acordado", "Keep the Mac awake")))
                        .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
                    Spacer(minLength: 0)
                    Toggle(L10n.t("Manter o Mac acordado", "Keep the Mac awake"), isOn: Binding(get: { power.keepingAwake }, set: { _ in power.toggleAwake() }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(Palette.accent)
                }
                .padding(.horizontal, 12).frame(height: 38)
                .panelCard(cornerRadius: 11)
                .help(L10n.t("Evita o repouso automático do sistema. Fechar a tampa ou escolher Repousar continua funcionando.", "Prevents automatic system sleep. Closing the lid or choosing Sleep still works."))
            }
        }
    }
}

struct ShelfView: View {
    var shelf: FileShelf

    var body: some View {
        VStack(spacing: 10) {
            Button { shelf.chooseFiles() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 22, weight: .light)).foregroundStyle(Palette.accent)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.t("Deixe aqui. Leve depois.", "Drop it here. Take it later.")).font(.system(size: 13, weight: .medium))
                        Text(L10n.t("Arraste arquivos para a notch ou clique para adicionar.", "Drag files onto the notch or click to add.")).font(.system(size: 10)).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    Image(systemName: "plus").foregroundStyle(Palette.muted)
                }
                .padding(14)
                .panelCard(cornerRadius: 12)
            }
            .buttonStyle(.plain)
            if shelf.files.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: "square.stack.3d.up").font(.system(size: 23, weight: .ultraLight)).foregroundStyle(Palette.muted)
                    Text(L10n.t("Sua bandeja está livre.", "Your shelf is empty.")).foregroundStyle(Palette.muted)
                    Text(L10n.t("Os originais continuam na pasta de origem.", "Originals stay in their folder.")).font(.system(size: 10)).foregroundStyle(Palette.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(shelf.files) { file in
                            HStack(spacing: 9) {
                                HStack(spacing: 9) {
                                    Image(nsImage: file.icon).resizable().frame(width: 24, height: 24)
                                    Text(file.name).font(.system(size: 11)).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                                .onDrag { NSItemProvider(contentsOf: file.url) ?? NSItemProvider() }
                                .onTapGesture(count: 2) { shelf.reveal(file) }
                                Button { shelf.reveal(file) } label: { Image(systemName: "magnifyingglass") }
                                    .help(L10n.t("Mostrar no Finder", "Show in Finder")).accessibilityLabel(L10n.t("Mostrar \(file.name) no Finder", "Show \(file.name) in Finder"))
                                Button { shelf.remove(file) } label: { Image(systemName: "xmark") }
                                    .help(L10n.t("Remover da bandeja", "Remove from shelf")).accessibilityLabel(L10n.t("Remover \(file.name) da bandeja", "Remove \(file.name) from shelf"))
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .panelCard(cornerRadius: 8)
                        }
                    }
                }
                HStack {
                    Text(L10n.t("\(shelf.files.count)/24 · Arraste para o Finder ou outro app", "\(shelf.files.count)/24 · Drag to Finder or another app")).font(.system(size: 9)).foregroundStyle(Palette.muted)
                    Spacer()
                    Button(L10n.t("Limpar", "Clear")) { shelf.clear() }.buttonStyle(.plain).font(.system(size: 10)).foregroundStyle(Palette.accent)
                }
            }
            if let message = shelf.message { Text(message).font(.system(size: 10)).foregroundStyle(.orange) }
        }
    }
}

struct NotesView: View {
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(L10n.t("Notas rápidas", "Quick notes")).font(.system(size: 12, weight: .medium))
                Spacer()
                Label(L10n.t("Salvo neste Mac", "Saved on this Mac"), systemImage: "checkmark.circle").font(.system(size: 9)).foregroundStyle(Palette.accent)
            }
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(L10n.t("Uma ideia, uma tarefa, algo para lembrar…", "An idea, a task, something to remember…"))
                        .font(.system(size: 13)).foregroundStyle(Palette.muted).padding(.horizontal, 5).padding(.top, 1)
                        .allowsHitTesting(false)
                }
                NimboTextEditor(text: $text, fontSize: 13, accessibilityLabel: L10n.t("Notas rápidas", "Quick notes"))
            }
            .padding(10)
            .panelCard(cornerRadius: 12)
            Text(L10n.t("Só suas notas. Sem conta, sem sincronização.", "Just your notes. No account, no sync.")).font(.system(size: 9)).foregroundStyle(Palette.muted)
        }
    }
}
