import AppKit
import SwiftUI
import NimboCore

/// Aba Volume do Nimbo: saída do sistema, volume geral e volume de cada app.
public struct MixerView: View {
    @ObservedObject private var model: MixerModel
    @FocusState private var focusedApp: String?

    public init(model: MixerModel) { self.model = model }

    public var body: some View {
        VStack(spacing: 8) {
            outputCard
            PermissionBanner(model: model)
            appList
        }
        .onAppear {
            model.setPanelVisible(true)
            focusedApp = model.keyboardOrder.first
        }
        .onDisappear { model.setPanelVisible(false) }
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            focusedApp = RowCommand.moveFocus(from: focusedApp, in: model.keyboardOrder,
                                              direction: press.key == .upArrow ? -1 : 1)
            return .handled
        }
    }

    // MARK: Saída e volume geral

    private var outputName: String { model.outputName.isEmpty ? L10n.t("Saída", "Output") : model.outputName }

    private var outputCard: some View {
        HStack(spacing: 8) {
            Image(systemName: "hifispeaker.fill")
                .font(.system(size: 12))
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            outputPicker
                .frame(maxWidth: model.hasMasterControl ? 130 : .infinity, alignment: .leading)
            if model.hasMasterControl {
                MuteButton(
                    muted: model.masterMuted,
                    symbol: RowPresentation.volumeSymbol(volume: model.masterVolume, muted: model.masterMuted),
                    muteLabel: L10n.t("Silenciar saída", "Mute output"),
                    unmuteLabel: L10n.t("Ativar som da saída", "Unmute output")
                ) { model.setMasterMuted(!model.masterMuted) }
                Slider(value: Binding(get: { Double(model.masterVolume) },
                                      set: { model.setMasterVolume(Float($0)) }), in: 0...1)
                    .controlSize(.small)
                    .tint(Palette.accent)
                    .opacity(model.masterMuted ? 0.45 : 1)
                    .accessibilityLabel(L10n.t("Volume geral de \(outputName)", "Main volume for \(outputName)"))
                    .accessibilityValue(RowPresentation.accessibilityValue(volume: model.masterVolume, muted: model.masterMuted))
                    .accessibilityAdjustableAction { direction in
                        model.setMasterVolume(RowPresentation.steppedMasterVolume(
                            model.masterVolume, direction: direction == .increment ? 1 : -1))
                    }
                PercentText(text: RowPresentation.volumeLabel(volume: model.masterVolume, muted: model.masterMuted))
            } else if !model.outputName.isEmpty {
                Text(RowPresentation.noMasterControl)
                    .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
                    .help(RowPresentation.noMasterControl)
            }
            moreMenu
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .panelCard(cornerRadius: 11)
    }

    @ViewBuilder private var outputPicker: some View {
        if model.outputDevices.count > 1 {
            Menu {
                ForEach(model.outputDevices) { device in
                    Button { model.selectOutput(device.id) } label: {
                        if device.id == model.outputDeviceID { Label(device.name, systemImage: "checkmark") }
                        else { Text(device.name) }
                    }
                }
            } label: {
                Text(outputName).font(.system(size: 12, weight: .medium)).lineLimit(1)
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: true, vertical: false)
            .help(L10n.t("Escolher a saída de áudio", "Choose the audio output"))
            .accessibilityLabel(L10n.t("Saída: \(outputName)", "Output: \(outputName)"))
        } else {
            Text(outputName).font(.system(size: 12, weight: .medium)).lineLimit(1)
        }
    }

    private var moreMenu: some View {
        Menu {
            Button(RowPresentation.resetAll) { model.resetAll() }
                .disabled(model.settings.isEmpty)
            Button(RowPresentation.forgetClosedTitle(count: model.closedAppSettingsCount)) { model.forgetClosedApps() }
                .disabled(model.closedAppSettingsCount == 0)
            Button(RowPresentation.showHiddenTitle(count: model.hiddenApps.count)) { model.unhideAll() }
                .disabled(model.hiddenApps.isEmpty)
        } label: {
            Image(systemName: "ellipsis.circle").foregroundStyle(Palette.muted)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.t("Mais opções do volume", "More volume options"))
        .accessibilityLabel(L10n.t("Mais opções do volume", "More volume options"))
    }

    // MARK: Apps

    @ViewBuilder private var appList: some View {
        if model.apps.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "speaker.slash")
                    .font(.system(size: 22, weight: .ultraLight)).foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
                Text(RowPresentation.emptyTitle).foregroundStyle(Palette.muted)
                Text(RowPresentation.emptyDetail).font(.system(size: 10)).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 5) {
                    if model.mainApps.isEmpty {
                        Text(RowPresentation.nothingPlaying)
                            .font(.system(size: 10)).foregroundStyle(Palette.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4).padding(.vertical, 4)
                    }
                    ForEach(model.mainApps) { app in row(app) }
                    if !model.idleApps.isEmpty {
                        idleSectionHeader
                        if model.showIdleApps {
                            ForEach(model.idleApps) { app in row(app) }
                        }
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func row(_ app: AudioApp) -> some View {
        AppRowView(model: model, app: app)
            .focusable()
            .focusEffectDisabled()
            .focused($focusedApp, equals: app.id)
            .overlay(RoundedRectangle(cornerRadius: 10)
                .stroke(focusedApp == app.id ? Palette.accent.opacity(0.5) : .clear, lineWidth: 1))
            .onKeyPress { press in
                guard let command = RowCommand.command(for: press.key, characters: press.characters) else {
                    return .ignored
                }
                model.perform(command, on: app)
                return .handled
            }
    }

    private var idleSectionHeader: some View {
        Button { model.setShowIdleApps(!model.showIdleApps) } label: {
            HStack(spacing: 4) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .rotationEffect(.degrees(model.showIdleApps ? 90 : 0))
                    .accessibilityHidden(true)
                Text(RowPresentation.idleSectionTitle(count: model.idleApps.count))
                    .font(.system(size: 10, weight: .medium))
                Spacer()
            }
            .foregroundStyle(Palette.muted)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .padding(.top, 6)
        .padding(.bottom, 2)
        .accessibilityValue(model.showIdleApps ? L10n.t("aberta", "expanded") : L10n.t("fechada", "collapsed"))
    }
}

// MARK: - Linha de um app

struct AppRowView: View {
    @ObservedObject var model: MixerModel
    let app: AudioApp

    var body: some View {
        let setting = model.setting(for: app)

        HStack(spacing: 10) {
            Image(nsImage: app.icon)
                .resizable()
                .frame(width: 24, height: 24)
                .opacity(app.isPlaying ? 1 : 0.5)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(app.name)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .accessibilityLabel(app.isPlaying ? L10n.t("\(app.name), tocando", "\(app.name), playing") : app.name)
                    if model.isPinned(app) {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8)).foregroundStyle(Palette.muted)
                            .help(L10n.t("Fixado no topo", "Pinned to top")).accessibilityLabel(L10n.t("fixado", "pinned"))
                    }
                    if app.isPlaying {
                        Circle().fill(Palette.accent).frame(width: 5, height: 5)
                            .help(L10n.t("Tocando agora", "Playing now")).accessibilityHidden(true)
                    }
                    Spacer()
                    if app.isUsingMic {
                        Label {
                            Text(RowPresentation.micBadge).foregroundStyle(Palette.muted)
                        } icon: {
                            Image(systemName: "mic.fill").foregroundStyle(.orange)
                        }
                        .font(.system(size: 9))
                        .help(RowPresentation.micHelp)
                    } else if !setting.isDefault {
                        Button { model.reset(app) } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.muted)
                                .frame(width: 22, height: 16)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(L10n.t("Voltar para 100%", "Reset to 100%"))
                        .accessibilityLabel(L10n.t("Voltar \(app.name) para 100%", "Reset \(app.name) to 100%"))
                    }
                }
                .frame(height: 16)

                HStack(spacing: 8) {
                    MuteButton(
                        muted: setting.muted,
                        symbol: RowPresentation.volumeSymbol(volume: setting.volume, muted: setting.muted),
                        muteLabel: L10n.t("Silenciar \(app.name)", "Mute \(app.name)"),
                        unmuteLabel: L10n.t("Ativar som de \(app.name)", "Unmute \(app.name)")
                    ) { model.toggleMute(for: app) }
                    Slider(
                        value: Binding(
                            // No mudo o slider mostra o nível salvo (esmaecido): é para onde o som volta.
                            get: { Double(setting.volume) },
                            set: { model.setVolume(RowPresentation.snappedVolume($0), for: app) }
                        ),
                        in: 0...Double(AppSetting.maxVolume)
                    )
                    .controlSize(.small)
                    .tint(Palette.accent)
                    .opacity(setting.muted ? 0.45 : 1)
                    .accessibilityLabel(L10n.t("Volume de \(app.name)", "Volume for \(app.name)"))
                    .accessibilityValue(RowPresentation.accessibilityValue(volume: setting.volume, muted: setting.muted))
                    .accessibilityAdjustableAction { direction in
                        let next = RowPresentation.steppedVolume(from: setting, direction: direction == .increment ? 1 : -1)
                        model.setVolume(next, for: app)
                    }
                    PercentText(text: RowPresentation.volumeLabel(volume: setting.volume, muted: setting.muted))
                }
                .disabled(app.isUsingMic)
                .opacity(app.isUsingMic ? 0.4 : 1)

                statusLine(setting: setting)
                    .padding(.leading, 28)
                    .frame(height: 11)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .panelCard(cornerRadius: 10)
        .contentShape(Rectangle())
        .contextMenu {
            Button(setting.muted ? L10n.t("Ativar som", "Unmute") : L10n.t("Silenciar", "Mute")) { model.toggleMute(for: app) }
                .disabled(app.isUsingMic)
            Button(L10n.t("Voltar para 100%", "Reset to 100%")) { model.reset(app) }
                .disabled(app.isUsingMic || setting.isDefault)
            Divider()
            Button(model.isPinned(app) ? RowPresentation.unpin : RowPresentation.pin) { model.togglePin(app) }
            Button(RowPresentation.hide) { model.hide(app) }
        }
    }

    /// Linha de altura fixa abaixo do slider: erro, aviso de chamada ou medidor.
    @ViewBuilder
    private func statusLine(setting: AppSetting) -> some View {
        switch RowPresentation.status(
            isUsingMic: app.isUsingMic, setting: setting,
            error: model.tapErrors[app.id], level: model.levels[app.id]
        ) {
        case .error(let error):
            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    .accessibilityHidden(true)
                Text(RowPresentation.errorNotice).foregroundStyle(Palette.muted)
                Button(L10n.t("Tentar de novo", "Try again")) { model.retry(app) }
                    .buttonStyle(.plain).foregroundStyle(Palette.accent)
                Spacer(minLength: 0)
            }
            .font(.system(size: 9))
            .lineLimit(1)
            .help(error)
        case .callNotice:
            Text(RowPresentation.micNotice)
                .font(.system(size: 9)).foregroundStyle(Palette.muted).lineLimit(1)
                .help(L10n.t("Seu ajuste volta a valer quando a chamada terminar.", "Your setting applies again when the call ends."))
        case .meter(let level):
            LevelMeter(level: level)
                .padding(.trailing, 48)
                .accessibilityHidden(true)
        case .empty:
            Color.clear
        }
    }
}

/// Medidor de pico E/D (escala em dB, −60…0).
struct LevelMeter: View {
    let level: AudioLevel

    var body: some View {
        VStack(spacing: 2) {
            bar(level.left)
            bar(level.right)
        }
        .frame(height: 6)
        .help(String(format: "E %.0f dB · D %.0f dB", db(level.left), db(level.right)))
    }

    private func db(_ v: Float) -> Float { 20 * log10(max(v, 0.000_001)) }

    private func bar(_ value: Float) -> some View {
        GeometryReader { geo in
            let fraction = CGFloat(max(0, min(1, (db(value) + 60) / 60)))
            ZStack(alignment: .leading) {
                Capsule().fill(Color(white: 0.16))
                Capsule()
                    .fill(value > 0.98 ? Color.red : Palette.accent.opacity(0.85))
                    .frame(width: geo.size.width * fraction)
            }
        }
    }
}

struct MuteButton: View {
    let muted: Bool
    let symbol: String
    /// Rótulos para o VoiceOver (ex.: "Silenciar Spotify" / "Ativar som de Spotify").
    let muteLabel: String
    let unmuteLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // Altura fixa: o ícone de mudo é mais alto e fazia a linha pular 2 pt.
            Image(systemName: symbol)
                .font(.system(size: 11))
                .frame(width: 20, height: 16, alignment: .leading)
                .foregroundStyle(muted ? Color.orange : .white)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(muted ? L10n.t("Ativar som", "Unmute") : L10n.t("Silenciar", "Mute"))
        .accessibilityLabel(muted ? unmuteLabel : muteLabel)
    }
}

struct PercentText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10)).monospacedDigit()
            .foregroundStyle(Palette.muted)
            .frame(width: 36, alignment: .trailing)
            .accessibilityHidden(true)
    }
}

// MARK: - Permissão

/// Aviso sobre a permissão "Gravação de Áudio do Sistema".
struct PermissionBanner: View {
    @ObservedObject var model: MixerModel

    struct Content: Equatable {
        enum Action: Equatable { case request, openSettings }

        let symbol: String
        let isWarning: Bool
        let message: String
        let buttonTitle: String
        let action: Action

        /// Nada a mostrar quando a permissão já foi concedida.
        static func forStatus(_ status: PermissionStatus) -> Content? {
            switch status {
            case .authorized:
                return nil
            case .unknown:
                return Content(
                    symbol: "info.circle.fill",
                    isWarning: false,
                    message: L10n.t("Para ajustar o volume de cada app, o macOS pede a permissão "
                        + "Gravação de Áudio do Sistema. Nenhum áudio é gravado nem sai do seu Mac.",
                        "To adjust each app's volume, macOS asks for the System Audio Recording "
                        + "permission. No audio is recorded or leaves your Mac."),
                    buttonTitle: L10n.t("Permitir…", "Allow…"),
                    action: .request
                )
            case .denied:
                return Content(
                    symbol: "exclamationmark.triangle.fill",
                    isWarning: true,
                    message: L10n.t("O Nimbo não tem permissão para ajustar o volume dos apps. "
                        + "Seus ajustes ficam salvos e voltam a valer quando você permitir.",
                        "Nimbo doesn't have permission to adjust app volumes. "
                        + "Your settings are saved and apply again once you allow it."),
                    buttonTitle: L10n.t("Abrir Ajustes", "Open Settings"),
                    action: .openSettings
                )
            }
        }
    }

    var body: some View {
        if let content = Content.forStatus(model.permission) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: content.symbol)
                    .foregroundStyle(content.isWarning ? Color.orange : Palette.accent)
                    .accessibilityHidden(true)
                Text(content.message)
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(content.buttonTitle) {
                    switch content.action {
                    case .request: model.requestPermission()
                    case .openSettings: model.openPermissionSettings()
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.accent)
                .disabled(content.action == .request && model.isRequestingPermission)
            }
            .padding(10)
            .panelCard(cornerRadius: 11)
        }
    }
}

// MARK: - Ajustes

/// Seção Volume da janela de Ajustes do Nimbo.
public struct MixerSettingsView: View {
    @ObservedObject private var model: MixerModel

    public init(model: MixerModel) { self.model = model }

    public var body: some View {
        Form {
            Section(L10n.t("Permissão", "Permission")) {
                LabeledContent(L10n.t("Gravação de Áudio do Sistema", "System Audio Recording")) {
                    switch model.permission {
                    case .authorized: Text(L10n.t("Permitida", "Allowed")).foregroundStyle(.secondary)
                    case .unknown: Button(L10n.t("Permitir…", "Allow…")) { model.requestPermission() }.disabled(model.isRequestingPermission)
                    case .denied: Button(L10n.t("Abrir Ajustes do Sistema", "Open System Settings")) { model.openPermissionSettings() }
                    }
                }
                Text(L10n.t("Necessária só para ajustar o volume de cada app. Nenhum áudio é gravado nem sai do Mac.", "Only needed to adjust each app's volume. No audio is recorded or leaves the Mac."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("Saída", "Output")) {
                if model.outputDevices.count > 1 {
                    Picker(L10n.t("Dispositivo de saída", "Output device"), selection: Binding(get: { model.outputDeviceID },
                                                                      set: { model.selectOutput($0) })) {
                        ForEach(model.outputDevices) { device in Text(device.name).tag(device.id) }
                    }
                } else {
                    LabeledContent(L10n.t("Dispositivo de saída", "Output device"), value: model.outputName.isEmpty ? "—" : model.outputName)
                }
                if model.hasMasterControl {
                    LabeledContent(L10n.t("Volume geral", "Main volume")) {
                        Slider(value: Binding(get: { Double(model.masterVolume) }, set: { model.setMasterVolume(Float($0)) }), in: 0...1)
                            .frame(width: 200)
                    }
                }
            }
            Section("Apps") {
                Toggle(L10n.t("Mostrar apps sem áudio na lista", "Show apps without audio in the list"), isOn: Binding(get: { model.showIdleApps },
                                                                       set: { model.setShowIdleApps($0) }))
                LabeledContent(L10n.t("Apps com ajuste salvo", "Apps with saved settings"), value: "\(model.settings.count)")
                HStack {
                    Button(RowPresentation.resetAll) { model.resetAll() }.disabled(model.settings.isEmpty)
                    Button(RowPresentation.forgetClosedTitle(count: model.closedAppSettingsCount)) { model.forgetClosedApps() }
                        .disabled(model.closedAppSettingsCount == 0)
                }
                Button(RowPresentation.showHiddenTitle(count: model.hiddenApps.count)) { model.unhideAll() }
                    .disabled(model.hiddenApps.isEmpty)
            }
        }
        .formStyle(.grouped)
        .onAppear { model.refreshOutputDevices(); model.refreshPermission() }
    }
}
