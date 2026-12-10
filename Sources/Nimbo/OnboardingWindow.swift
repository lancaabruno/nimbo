import AppKit
import NimboCore
import NimboMixer
import SwiftUI

/// Boas-vindas na primeira abertura: apresenta o Nimbo, o que cada parte faz e pede as
/// permissões num lugar só. Segue o modo claro ou escuro do macOS.
@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    static let doneKey = "onboarding.welcomeDone"
    static var isDone: Bool { UserDefaults.standard.bool(forKey: doneKey) }

    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) { self.model = model }

    func show() {
        if window == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 580),
                                  styleMask: [.titled, .closable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: OnboardingView(model: model) { [weak self] in self?.finish() })
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func finish() {
        window?.close()
        model.expand()
    }

    /// Fechar pelo botão vermelho também conta: o Nimbo não insiste a cada abertura.
    func windowWillClose(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: Self.doneKey)
        window = nil
    }
}

// MARK: - Páginas

private enum OnboardingPage: Int, CaseIterable {
    case welcome, personalize, layout, notch, system, agents, permissions, ready
}

struct OnboardingView: View {
    var model: AppModel
    var finish: () -> Void
    @State private var page = OnboardingPage.welcome
    @State private var forward = true
    /// Cor sendo arrastada no espectro: a janela toda acompanha antes de salvar.
    @State private var previewAccent: AccentTheme?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var theme: AccentTheme { previewAccent ?? ThemeStore.shared.accent }
    /// O destaque claro some sobre o branco: no modo claro, a versão escura dele.
    private var accentInk: Color { scheme == .dark ? theme.color : theme.deep }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                content
                    .id(page)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            footer
        }
        .frame(width: 640, height: 580)
        .background(OnboardingBackdrop(accent: theme.color))
        .tint(accentInk)
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .welcome: WelcomePage(accentInk: accentInk)
        case .personalize: PersonalizePage(preview: $previewAccent, accent: theme)
        case .layout: LayoutPage(model: model, accentInk: accentInk)
        case .notch:
            FeaturePage(
                hero: NotchPreview(left: .artwork, right: .wave),
                title: L10n.t("Sua notch, viva", "Your notch, alive"),
                subtitle: L10n.t("Passe o mouse na notch e tudo está a um gesto: sem janelas, sem Dock.",
                                 "Hover over the notch and everything is one gesture away: no windows, no Dock."),
                points: [
                    ("music.note", L10n.t("Música do Apple Music ou Spotify, com capa e controles", "Apple Music or Spotify, with artwork and controls")),
                    ("slider.vertical.3", L10n.t("Volume de cada app, separado", "Volume for each app, separately")),
                    ("calendar", L10n.t("Sua agenda, com o botão Entrar nas videochamadas", "Your calendar, with a Join button for video calls")),
                    ("circle.dotted.circle", L10n.t("Timer de foco, clima, arquivos e notas rápidas", "Focus timer, weather, a file shelf and quick notes")),
                    ("rectangle.topthird.inset.filled", L10n.t("Recolhida, mostra o que você escolher: bateria, relógio, clima…", "Collapsed, it shows what you choose: battery, clock, weather…")),
                ], accentInk: accentInk)
        case .system:
            FeaturePage(
                hero: NotchPreview(left: .symbol("speaker.wave.2.fill"), right: .level(0.62)),
                title: L10n.t("Avisos do sistema, no lugar certo", "System alerts, in the right place"),
                subtitle: L10n.t("O Nimbo troca os avisos que cobrem a tela por uma linha discreta na notch.",
                                 "Nimbo replaces the pop-ups that cover your screen with a quiet line in the notch."),
                points: [
                    ("speaker.wave.2", L10n.t("Volume e brilho pelas teclas, sem o aviso do macOS", "Volume and brightness keys, without the macOS overlay")),
                    ("headphones", L10n.t("Fones Bluetooth conectando, com a bateria", "Bluetooth headphones connecting, with battery")),
                    ("moon", L10n.t("Foco do macOS e espelhamento de tela", "macOS Focus and screen mirroring")),
                    ("airplayaudio", L10n.t("Aceite ou recuse AirDrop pela notch", "Accept or decline AirDrop from the notch")),
                ], accentInk: accentInk)
        case .agents:
            FeaturePage(
                hero: NotchPreview(left: .mascot, right: .text("2")),
                title: L10n.t("Um companheiro para seus agentes", "A companion for your AI agents"),
                subtitle: L10n.t("Com Claude Code ou Codex, o mascote mostra o que está acontecendo enquanto você faz outra coisa.",
                                 "With Claude Code or Codex, the mascot shows what's happening while you do something else."),
                points: [
                    ("sparkles", L10n.t("Pensando, trabalhando, terminou ou precisa de você", "Thinking, working, done or needs you")),
                    ("questionmark.bubble", L10n.t("Responda perguntas e decisões direto na notch", "Answer questions and decisions right in the notch")),
                    ("bell", L10n.t("Um som curto ao terminar; Não perturbe quando quiser silêncio", "A short sound when done; Do Not Disturb when you want quiet")),
                    ("lock", L10n.t("Tudo local: nada sai do seu Mac", "All local: nothing leaves your Mac")),
                ], accentInk: accentInk)
        case .permissions: PermissionsPage(model: model, mixer: model.mixer, accentInk: accentInk)
        case .ready: ReadyPage(accentInk: accentInk)
        }
    }

    private var footer: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(OnboardingPage.allCases, id: \.self) { item in
                    Capsule().fill(item == page ? accentInk : Color.secondary.opacity(0.3))
                        .frame(width: item == page ? 18 : 6, height: 6)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.t("Página \(page.rawValue + 1) de \(OnboardingPage.allCases.count)",
                                       "Page \(page.rawValue + 1) of \(OnboardingPage.allCases.count)"))
            Spacer()
            GlassGroup {
                HStack(spacing: 10) {
                    if page != .welcome {
                        Button(L10n.t("Voltar", "Back")) { go(-1) }
                            .glassButton(prominent: false)
                            .keyboardShortcut(.leftArrow, modifiers: [])
                    }
                    Button(page == .ready ? L10n.t("Começar", "Get Started")
                           : page == .welcome ? L10n.t("Conhecer o Nimbo", "Take the Tour") : L10n.t("Continuar", "Continue")) {
                        page == .ready ? finish() : go(1)
                    }
                    .glassButton(prominent: true)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(.horizontal, 28).padding(.vertical, 20)
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: page)
    }

    private func go(_ step: Int) {
        guard let next = OnboardingPage(rawValue: page.rawValue + step) else { return }
        forward = step > 0
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.12)) { page = next }
    }
}

// MARK: - Liquid Glass

/// Liquid Glass no macOS 26 ou mais novo; antes disso, material translúcido com o mesmo desenho.
/// As APIs de vidro só existem a partir do SDK do macOS 26 (Swift 6.2, Xcode 26): compilado
/// com um SDK mais antigo (o CI, por exemplo), fica só o material.
private extension View {
    @ViewBuilder func glassCard(cornerRadius: CGFloat, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            glassEffect(tint.map { Glass.regular.tint($0) } ?? .regular, in: shape)
        } else {
            materialCard(shape, tint: tint)
        }
        #else
        materialCard(shape, tint: tint)
        #endif
    }

    private func materialCard(_ shape: RoundedRectangle, tint: Color?) -> some View {
        background((tint ?? .clear).opacity(0.5), in: shape)
            .background(.regularMaterial, in: shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
    }

    @ViewBuilder func glassButton(prominent: Bool) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            if prominent { buttonStyle(.glassProminent).controlSize(.large) }
            else { buttonStyle(.glass).controlSize(.large) }
        } else {
            borderedButton(prominent: prominent)
        }
        #else
        borderedButton(prominent: prominent)
        #endif
    }

    @ViewBuilder private func borderedButton(prominent: Bool) -> some View {
        if prominent { buttonStyle(.borderedProminent).controlSize(.large) }
        else { buttonStyle(.bordered).controlSize(.large) }
    }
}

/// Junta os vidros vizinhos (os botões do rodapé) para se fundirem como no sistema.
private struct GlassGroup<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) { GlassEffectContainer(spacing: 12) { content } } else { content }
        #else
        content
        #endif
    }
}

/// Fundo com manchas suaves do destaque: dá cor para o vidro refratar, nos modos claro e escuro.
private struct OnboardingBackdrop: View {
    let accent: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            Circle().fill(accent.opacity(scheme == .dark ? 0.32 : 0.38))
                .frame(width: 420).blur(radius: 90).offset(x: -210, y: -190)
            Circle().fill(Color.purple.opacity(scheme == .dark ? 0.22 : 0.16))
                .frame(width: 360).blur(radius: 100).offset(x: 240, y: 170)
            Circle().fill(accent.opacity(scheme == .dark ? 0.14 : 0.18))
                .frame(width: 300).blur(radius: 80).offset(x: 220, y: -220)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - Boas-vindas

private struct WelcomePage: View {
    let accentInk: Color

    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            MascotView(mood: .happy, size: 112, animated: true)
                .padding(22)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 34, style: .continuous))
                .shadow(color: accentInk.opacity(0.35), radius: 24, y: 8)
            VStack(spacing: 8) {
                Text(L10n.t("Boas-vindas ao Nimbo", "Welcome to Nimbo"))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text(L10n.t("Uma notch mais tranquila para o seu Mac.", "A calmer notch for your Mac."))
                    .font(.system(size: 15)).foregroundStyle(.secondary)
            }
            Text(L10n.t("Local, sem conta e sem telemetria.", "Local, no account, no telemetry."))
                .font(.system(size: 12, weight: .medium)).foregroundStyle(accentInk)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .glassCard(cornerRadius: 20)
            if AppInstaller.shouldOfferMove { MoveToApplicationsBanner() }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 48).padding(.top, 28)
        .multilineTextAlignment(.center)
    }
}

/// Aberto direto do Downloads, o macOS roda o app de um lugar temporário e as atualizações
/// não conseguem trocá-lo. Um clique move para Aplicativos e reabre.
private struct MoveToApplicationsBanner: View {
    @State private var error: String?

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "folder.badge.plus").font(.system(size: 16)).foregroundStyle(.orange)
                Text(L10n.t("O Nimbo não está na pasta Aplicativos.", "Nimbo isn't in the Applications folder."))
                    .font(.system(size: 12))
                Spacer(minLength: 8)
                Button(L10n.t("Mover e reabrir", "Move and Relaunch")) {
                    do { try AppInstaller.moveToApplications() } catch { self.error = error.localizedDescription }
                }
                .controlSize(.small)
            }
            if let error { Text(error).font(.caption).foregroundStyle(.orange) }
        }
        .padding(12)
        .glassCard(cornerRadius: 14, tint: .orange.opacity(0.15))
        .frame(maxWidth: 440)
    }
}

// MARK: - Personalizar

private struct PersonalizePage: View {
    @Binding var preview: AccentTheme?
    let accent: AccentTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Deixe com a sua cara", "Make it yours"))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(L10n.t("Escolha quem mora na sua notch e a cor dele. Dá para trocar quando quiser em Ajustes → Aparência.",
                            "Pick who lives in your notch and its color. You can change both anytime in Settings → Appearance."))
                    .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            MascotPicker(accent: accent, size: 64)
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.t("Cor", "Color")).font(.system(size: 13, weight: .medium))
                AccentSpectrumPicker(preview: $preview)
            }
            .padding(18)
            .glassCard(cornerRadius: 20)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 44).padding(.top, 44)
    }
}

// MARK: - Arrumação

private struct LayoutPage: View {
    var model: AppModel
    let accentInk: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Do seu jeito", "Arrange it your way"))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(L10n.t("Coloque as abas na ordem que preferir e esconda as que não usa. Tudo isso fica em Ajustes → Geral.",
                            "Put the tabs in the order you like and hide the ones you don't use. It's all in Settings → General."))
                    .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            ScrollView(.vertical) {
                TabArrangementEditor(model: model, dense: true)
                    .font(.system(size: 13))
                    .padding(.horizontal, 16).padding(.vertical, 8)
            }
            .scrollIndicators(.never)
            .glassCard(cornerRadius: 20)
            HStack(spacing: 14) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 18, weight: .medium)).foregroundStyle(accentInk)
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Redimensione pelo canto", "Resize from the corner"))
                        .font(.system(size: 13, weight: .semibold))
                    Text(L10n.t("Com o painel aberto, arraste um dos cantos de baixo para deixá-lo maior ou menor.",
                                "With the panel open, drag either bottom corner to make it bigger or smaller."))
                        .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .glassCard(cornerRadius: 20)
        }
        .padding(.horizontal, 44).padding(.top, 36).padding(.bottom, 8)
    }
}

// MARK: - Recursos

private struct FeaturePage<Hero: View>: View {
    let hero: Hero
    let title: String
    let subtitle: String
    let points: [(symbol: String, text: String)]
    let accentInk: Color

    var body: some View {
        VStack(spacing: 0) {
            hero
                .frame(maxWidth: .infinity).frame(height: 150)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.system(size: 24, weight: .bold, design: .rounded))
                    Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(points, id: \.text) { point in
                        HStack(spacing: 12) {
                            Image(systemName: point.symbol)
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(accentInk)
                                .frame(width: 30, height: 30)
                                .glassCard(cornerRadius: 9)
                            Text(point.text).font(.system(size: 13))
                        }
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 20)
            }
            .padding(.horizontal, 44).padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
    }
}

/// Uma notch desenhada, com o conteúdo de cada página dos dois lados da câmera.
private struct NotchPreview: View {
    enum Side { case artwork, wave, mascot, symbol(String), level(Double), text(String) }
    let left: Side
    let right: Side

    var body: some View {
        HStack(spacing: 0) {
            side(left).frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: 120)
            side(right).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 30)
        .frame(width: 330, height: 44)
        .background(NotchShape().fill(.black))
        .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
        .foregroundStyle(.white)
        .frame(maxHeight: .infinity, alignment: .center)
    }

    @ViewBuilder private func side(_ side: Side) -> some View {
        switch side {
        case .artwork:
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [Palette.accent, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 24, height: 24)
        case .wave:
            Image(systemName: "waveform").font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.accent)
                .symbolEffect(.variableColor.iterative, options: .repeating)
        case .mascot:
            MascotView(mood: .typing, size: 26, animated: true)
        case .symbol(let name):
            Image(systemName: name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.accent)
        case .level(let value):
            LevelBar(level: value)
        case .text(let value):
            Text(value).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(Palette.accent)
        }
    }
}

// MARK: - Permissões

private struct PermissionsPage: View {
    var model: AppModel
    @ObservedObject var mixer: MixerModel
    let accentInk: Color

    private var indicators: SystemIndicators { model.indicators }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Algumas permissões", "A few permissions"))
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(L10n.t("O macOS pede que você libere cada uma. Pule o que não quiser: o resto continua funcionando, e dá para mudar depois em Ajustes.",
                            "macOS asks you to allow each one. Skip what you don't want: everything else keeps working, and you can change it later in Settings."))
                    .font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                if indicators.needsAccessibility {
                    row(symbol: "keyboard", title: L10n.t("Acessibilidade", "Accessibility"),
                        detail: L10n.t("Teclas de volume e brilho na notch e respostas ao AirDrop.",
                                       "Volume and brightness keys in the notch, and answering AirDrop."),
                        granted: indicators.accessibilityGranted) { indicators.requestAccessibility() }
                    Divider().padding(.leading, 54)
                }
                row(symbol: "waveform", title: L10n.t("Gravação de Áudio do Sistema", "System Audio Recording"),
                    detail: L10n.t("Volume de cada app. Nada é gravado nem sai do Mac.", "Per-app volume. Nothing is recorded or leaves your Mac."),
                    granted: mixer.hasAudioPermission) { mixer.requestAudioPermission() }
                if model.calendar.access != .restricted {
                    Divider().padding(.leading, 54)
                    row(symbol: "calendar", title: L10n.t("Calendários", "Calendars"),
                        detail: L10n.t("Próximos eventos na aba Calendário e no Resumo. Só leitura.",
                                       "Upcoming events in the Calendar tab and the Overview. Read-only."),
                        granted: model.calendar.access == .granted,
                        action: model.calendar.access == .notDetermined ? L10n.t("Permitir", "Allow") : L10n.t("Abrir Ajustes", "Open Settings")) {
                        Task { await model.calendar.connect() }
                    }
                }
                if indicators.showFocusMode {
                    Divider().padding(.leading, 54)
                    row(symbol: "moon", title: L10n.t("Acesso Total ao Disco", "Full Disk Access"),
                        detail: L10n.t("Mostrar o Foco do macOS ativo. Adicione o Nimbo na lista e ative.",
                                       "Show the active macOS Focus. Add Nimbo to the list and turn it on."),
                        granted: indicators.focusAccessGranted, action: L10n.t("Abrir Ajustes", "Open Settings")) {
                        indicators.openFullDiskAccessSettings()
                    }
                }
                Divider().padding(.leading, 54)
                HStack(spacing: 14) {
                    icon("power")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Abrir ao iniciar sessão", "Open at login")).font(.system(size: 13, weight: .medium))
                        Text(L10n.t("O Nimbo fica pronto sempre que você liga o Mac.", "Nimbo is ready whenever you start your Mac."))
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(get: { model.preferences.launchAtLogin },
                                             set: { model.preferences.setLaunchAtLogin($0) }))
                        .toggleStyle(.switch).labelsHidden()
                        .accessibilityLabel(L10n.t("Abrir ao iniciar sessão", "Open at login"))
                }
                .padding(.vertical, 12)
            }
            .padding(.horizontal, 16)
            .glassCard(cornerRadius: 20)
            Text(L10n.t("Música pede permissão quando você conectar o Apple Music ou o Spotify na aba Música.",
                        "Music asks for permission when you connect Apple Music or Spotify in the Music tab."))
                .font(.system(size: 11)).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 44).padding(.top, 44)
        // Confere enquanto a página está aberta: o usuário libera nos Ajustes do Sistema e volta.
        .task {
            while !Task.isCancelled {
                indicators.refreshPermissions()
                mixer.refreshAudioPermission()
                model.calendar.refreshAccess()
                model.preferences.refreshLaunchAtLogin()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(accentInk)
            .frame(width: 30, height: 30)
            .glassCard(cornerRadius: 9)
            .accessibilityHidden(true)
    }

    private func row(symbol: String, title: String, detail: String, granted: Bool,
                     action: String = L10n.t("Permitir", "Allow"), perform: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            icon(symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if granted {
                Label(L10n.t("Permitido", "Allowed"), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.green)
            } else {
                Button(action, action: perform).glassButton(prominent: false).controlSize(.small)
            }
        }
        .padding(.vertical, 12)
        .animation(.easeOut(duration: 0.2), value: granted)
    }
}

// MARK: - Pronto

private struct ReadyPage: View {
    let accentInk: Color

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 0)
            NotchPreview(left: .mascot, right: .symbol("battery.75percent"))
                .frame(height: 60)
            Text(L10n.t("Tudo pronto", "You're all set"))
                .font(.system(size: 28, weight: .bold, design: .rounded))
            VStack(alignment: .leading, spacing: 10) {
                tip("cursorarrow.motionlines", L10n.t("Passe o mouse na notch para abrir", "Hover over the notch to open it"))
                tip("menubar.rectangle", L10n.t("O ícone na barra de menus tem Ajustes e atualizações", "The menu bar icon has Settings and updates"))
                tip("arrow.up.left.and.arrow.down.right", L10n.t("Arraste um canto de baixo do painel para redimensionar", "Drag a bottom corner of the panel to resize it"))
                tip("gearshape", L10n.t("⌘, com o painel aberto abre os Ajustes", "⌘, with the panel open opens Settings"))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 48)
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(accentInk).frame(width: 22)
            Text(text).font(.system(size: 13))
        }
    }
}

// MARK: - Instalação

@MainActor
enum AppInstaller {
    private static let destination = URL(fileURLWithPath: "/Applications/Nimbo.app")

    /// Só para o app empacotado fora de /Applications (não para o build de desenvolvimento).
    static var shouldOfferMove: Bool {
        let url = Bundle.main.bundleURL
        return url.pathExtension == "app" && !url.path.hasPrefix("/Applications/")
    }

    /// Copia para Aplicativos (uma cópia antiga vai para o Lixo), abre a cópia nova e fecha esta.
    static func moveToApplications() throws {
        let source = Bundle.main.bundleURL
        let fm = FileManager.default
        if fm.fileExists(atPath: destination.path) {
            try fm.trashItem(at: destination, resultingItemURL: nil)
        }
        try fm.copyItem(at: source, to: destination)
        _ = try? Process.run(URL(fileURLWithPath: "/usr/bin/xattr"), arguments: ["-dr", "com.apple.quarantine", destination.path])
        // Só um Nimbo roda por vez: a cópia nova abre depois que esta fechar.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$2\"", "nimbo-move",
                             String(ProcessInfo.processInfo.processIdentifier), destination.path]
        try process.run()
        // A cópia original (ex.: Downloads) vai para o Lixo; a de um local temporário o macOS apaga.
        if !source.path.contains("/AppTranslocation/") { try? fm.trashItem(at: source, resultingItemURL: nil) }
        NSApp.terminate(nil)
    }
}
