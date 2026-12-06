import SwiftUI
import UniformTypeIdentifiers
import NimboCore
import NimboMixer

struct NotchShape: Shape {
    func path(in rect: CGRect) -> Path {
        let shoulder: CGFloat = 10
        let radius: CGFloat = min(25, rect.height * 0.48)
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: .zero)
        p.addLine(to: CGPoint(x: w, y: 0))
        p.addQuadCurve(to: CGPoint(x: w - shoulder, y: shoulder), control: CGPoint(x: w - shoulder, y: 0))
        p.addLine(to: CGPoint(x: w - shoulder, y: h - radius))
        p.addQuadCurve(to: CGPoint(x: w - shoulder - radius, y: h), control: CGPoint(x: w - shoulder, y: h))
        p.addLine(to: CGPoint(x: shoulder + radius, y: h))
        p.addQuadCurve(to: CGPoint(x: shoulder, y: h - radius), control: CGPoint(x: shoulder, y: h))
        p.addLine(to: CGPoint(x: shoulder, y: shoulder))
        p.addQuadCurve(to: .zero, control: CGPoint(x: shoulder, y: 0))
        p.closeSubpath()
        return p
    }
}

struct NotchView: View {
    @Bindable var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var surfaceOpacity: Double { reduceTransparency ? 1 : model.backgroundOpacity }
    private var compact: Bool { model.geometry.expandedWidth < 520 }
    private var contentViewportHeight: CGFloat { max(1, model.geometry.bodyHeight - 100) }
    private var contentMinimumHeight: CGFloat {
        switch model.tab {
        case .focus: return compact ? 176 : 208
        case .weather: return compact ? 184 : 208
        case .music: return model.music.message == nil ? 184 : 224
        case .volume: return 176
        case .agents: return model.agents.preferredHeight
        case .files: return 190
        case .notes: return 180
        }
    }

    @ViewBuilder private var page: some View {
        switch model.tab {
        case .focus: FocusView(timer: model.focus, power: model.power, compact: compact)
        case .weather: WeatherView(weather: model.weather, compact: compact)
        case .music: MusicView(music: model.music)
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
                    ScrollView(.vertical) {
                        page.frame(width: model.geometry.expandedWidth - 48,
                                   height: max(contentMinimumHeight, contentViewportHeight))
                    }
                    .frame(height: contentViewportHeight)
                    footer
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
        .frame(width: model.presentationWidth, height: model.presentationHeight, alignment: .top)
        .background(NotchShape().fill(.black.opacity(surfaceOpacity)))
        .clipShape(NotchShape())
        .overlay(NotchShape().stroke(model.isDropTargeted ? Palette.mint : .clear, lineWidth: 1))
        .contentShape(NotchShape())
        .environment(\.panelSurfaceOpacity, surfaceOpacity)
        .opacity(model.visibility)
        .foregroundStyle(.white)
        .font(.system(size: 12, design: .rounded))
        .preferredColorScheme(.dark)
        .onHover { if !model.isFullscreen { model.hover($0) } }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $model.isDropTargeted) { providers in
            model.tab = .files
            model.expand()
            return model.shelf.receive(providers)
        }
        .onChange(of: model.isDropTargeted) { _, targeted in
            if targeted { model.tab = .files; model.expand() }
        }
        .onExitCommand { model.collapse(force: true) }
    }

    /// Nimbus: só a caixa da decisão do agente, medida para a notch crescer na medida certa.
    private var nimbus: some View {
        let padding = AppModel.nimbusPadding
        let width = model.nimbusWidth - padding.horizontal * 2
        return ScrollView(.vertical) {
            DecisionCard(agents: model.agents)
                .frame(width: width)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.setNimbusContentHeight($0) }
        }
        .scrollIndicators(.automatic)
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
                headerIcon
                Text(model.isNimbus ? "nimbus" : "nimbo").font(.system(size: 14, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .frame(width: (model.isNimbus ? 54 : 44) * model.revealProgress, alignment: .leading)
                    .opacity(model.revealProgress).clipped()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: model.geometry.cameraWidth)
            HStack(spacing: 6) {
                Text(model.power.label).font(.system(size: 11, weight: .medium)).monospacedDigit()
                    .frame(width: 30 * model.revealProgress, alignment: .trailing)
                    .opacity(model.revealProgress).clipped()
                Image(systemName: model.power.symbol)
                    .font(.system(size: 16))
                    .foregroundStyle(model.power.percentage.map { $0 < 20 } == true ? .orange : Palette.mint)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Bateria: \(model.power.label)\(model.power.isCharging ? ", carregando" : "")")
        }
        .padding(.horizontal, 22 + 8 * model.revealProgress)
        .frame(width: model.presentationWidth)
        .frame(height: model.geometry.headerHeight)
        .contentShape(Rectangle())
        .onTapGesture { tapHeader() }
        .help(model.isNimbus ? "Abrir o painel completo" : "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Nimbo, bateria \(model.power.label)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tapHeader() }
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
                .foregroundStyle(Palette.mint)
        }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(model.visibleTabs, id: \.self) { tab in
                Button { model.tab = tab } label: {
                    Group {
                        if compact { Text(tab.rawValue) }
                        else { Label(tab.rawValue, systemImage: tab.symbol) }
                    }
                        .font(.system(size: compact ? 11 : 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(model.tab == tab ? Color(white: 0.15).opacity(surfaceOpacity) : .clear,
                                    in: RoundedRectangle(cornerRadius: 9))
                        .foregroundStyle(model.tab == tab ? .white : Palette.muted)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.tab == tab ? .isSelected : [])
            }
        }
        .padding(3)
        .panelCard(cornerRadius: 12)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: model.tab)
    }

    private var footer: some View {
        HStack {
            if model.preferences.showTagline {
                Circle().fill(Palette.mint).frame(width: 4, height: 4)
                Text("Um pouco mais de espaço mental.").font(.system(size: 10)).foregroundStyle(Palette.muted)
            }
            Spacer()
            if model.agents.preferences.doNotDisturb {
                Image(systemName: "moon.fill").font(.system(size: 10)).foregroundStyle(Palette.mint)
                    .help("Não perturbe ativo").accessibilityLabel("Não perturbe ativo")
            }
            Button { model.openSettings?(.general) } label: {
                Image(systemName: "gearshape")
                    .foregroundStyle(Palette.muted)
                    .frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Ajustes do Nimbo")
            .accessibilityLabel("Ajustes do Nimbo")
            Button { model.togglePin() } label: {
                Image(systemName: model.isPinned ? "pin.fill" : "pin")
                    .foregroundStyle(model.isPinned ? Palette.mint : Palette.muted)
            }
            .buttonStyle(.plain)
            .help(model.isPinned ? "Desafixar painel" : "Manter painel aberto")
            .accessibilityLabel(model.isPinned ? "Desafixar painel" : "Manter painel aberto")
            Menu {
                Button("Fechar painel") { model.collapse(force: true) }
                Button(model.agents.preferences.doNotDisturb ? "Desligar Não perturbe" : "Ligar Não perturbe") {
                    model.agents.setDoNotDisturb(!model.agents.preferences.doNotDisturb)
                }
                Button("Ajustes…") { model.openSettings?(.general) }
                Divider()
                Button("Sair do Nimbo") { NSApp.terminate(nil) }
            } label: { Image(systemName: "ellipsis").foregroundStyle(Palette.muted) }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("Opções do Nimbo")
        }
        .frame(height: 16)
    }
}

struct FocusView: View {
    var timer: FocusTimer
    var power: PowerMonitor
    var compact = false

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: compact ? 8 : 16) {
                        Text(timer.display)
                            .font(.system(size: compact ? 40 : 48, weight: .light, design: .rounded)).monospacedDigit()
                            .tracking(-1).foregroundStyle(Palette.mint).fixedSize()
                            .accessibilityLabel("Tempo restante: \(timer.display)")
                        Spacer(minLength: 0)
                        Button { timer.toggle() } label: {
                            Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: compact ? 34 : 42, height: compact ? 34 : 42)
                                .foregroundStyle(.black)
                                .background(Palette.mint, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(timer.isRunning ? "Pausar foco" : "Iniciar foco")
                    }
                    Text(timer.statusText).font(.system(size: 10)).foregroundStyle(Palette.muted)
                    ProgressView(value: timer.progress).tint(Palette.mint).scaleEffect(x: 1, y: 0.6)
                }
                .padding(compact ? 12 : 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .panelCard(cornerRadius: 16)

                VStack(alignment: .leading, spacing: compact ? 8 : 11) {
                    Text("Duração").font(.system(size: 11)).foregroundStyle(Palette.muted)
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
                            .help("Foco de \(minutes) minutos")
                            .accessibilityLabel("Foco de \(minutes) minutos")
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(timer.completedToday)").font(.system(size: 24, weight: .light)).foregroundStyle(Palette.mint)
                        Text("hoje").font(.system(size: 10)).foregroundStyle(Palette.muted)
                    }
                    Button { timer.reset() } label: { Label("Reiniciar", systemImage: "arrow.counterclockwise").font(.system(size: 10)) }
                        .buttonStyle(.plain).foregroundStyle(Palette.muted)
                }
                .padding(compact ? 12 : 14)
                .frame(width: compact ? 118 : 142, alignment: .leading)
                .frame(maxHeight: .infinity)
                .panelCard(cornerRadius: 16)
            }
            HStack(spacing: 9) {
                Image(systemName: power.keepingAwake ? "cup.and.saucer.fill" : "cup.and.saucer").foregroundStyle(Palette.mint)
                Text(power.error ?? (power.keepingAwake ? "Mac acordado enquanto o Nimbo estiver aberto" : "Manter o Mac acordado"))
                    .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
                Spacer(minLength: 0)
                Toggle("Manter o Mac acordado", isOn: Binding(get: { power.keepingAwake }, set: { _ in power.toggleAwake() }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(Palette.mint)
            }
            .padding(.horizontal, 12).frame(height: 38)
            .panelCard(cornerRadius: 11)
            .help("Evita o repouso automático do sistema. Fechar a tampa ou escolher Repousar continua funcionando.")
        }
    }
}

struct ShelfView: View {
    var shelf: FileShelf

    var body: some View {
        VStack(spacing: 10) {
            Button { shelf.chooseFiles() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 22, weight: .light)).foregroundStyle(Palette.mint)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Deixe aqui. Leve depois.").font(.system(size: 13, weight: .medium))
                        Text("Arraste arquivos para a notch ou clique para adicionar.").font(.system(size: 10)).foregroundStyle(Palette.muted)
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
                    Text("Sua bandeja está livre.").foregroundStyle(Palette.muted)
                    Text("Os originais continuam na pasta de origem.").font(.system(size: 10)).foregroundStyle(Palette.muted)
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
                                    .help("Mostrar no Finder").accessibilityLabel("Mostrar \(file.name) no Finder")
                                Button { shelf.remove(file) } label: { Image(systemName: "xmark") }
                                    .help("Remover da bandeja").accessibilityLabel("Remover \(file.name) da bandeja")
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .panelCard(cornerRadius: 8)
                        }
                    }
                }
                HStack {
                    Text("\(shelf.files.count)/24 · Arraste para o Finder ou outro app").font(.system(size: 9)).foregroundStyle(Palette.muted)
                    Spacer()
                    Button("Limpar") { shelf.clear() }.buttonStyle(.plain).font(.system(size: 10)).foregroundStyle(Palette.mint)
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
                Text("Notas rápidas").font(.system(size: 12, weight: .medium))
                Spacer()
                Label("Salvo neste Mac", systemImage: "checkmark.circle").font(.system(size: 9)).foregroundStyle(Palette.mint)
            }
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Uma ideia, uma tarefa, algo para lembrar…")
                        .font(.system(size: 13)).foregroundStyle(Palette.muted).padding(.horizontal, 5).padding(.top, 8)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(.system(size: 13, design: .rounded))
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel("Notas rápidas")
            }
            .padding(10)
            .panelCard(cornerRadius: 12)
            Text("Só suas notas. Sem conta, sem sincronização.").font(.system(size: 9)).foregroundStyle(Palette.muted)
        }
    }
}
