import SwiftUI
import NimboCore

/// Resumo: clima, agentes, música e notas lado a lado, como widgets. Cada widget leva à aba
/// completa; as notas se editam ali mesmo.
struct OverviewView: View {
    @Bindable var model: AppModel
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var spacing: CGFloat { compact ? 8 : 10 }

    var body: some View {
        Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
            GridRow {
                weather
                agents
            }
            GridRow {
                music
                notes
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { model.overviewSize = $0 }
        .onAppear { model.music.setVisible(true) }
        .onDisappear { model.music.setVisible(false) }
    }

    // MARK: Widgets

    private var weather: some View {
        let service = model.weather
        return widget(.weather) {
            if let forecast = service.forecast {
                HStack(spacing: 10) {
                    Image(systemName: forecast.condition.symbol).symbolRenderingMode(.hierarchical)
                        .font(.system(size: compact ? 24 : 28, weight: .light)).foregroundStyle(Palette.accent)
                    Text("\(Int(forecast.current.temperature_2m.rounded()))°")
                        .font(.system(size: compact ? 28 : 32, weight: .light, design: .rounded))
                        .monospacedDigit().fixedSize()
                    Spacer(minLength: 0)
                }
                Spacer(minLength: 0)
                Text(forecast.condition.label).font(.system(size: 11)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(service.location.name).lineLimit(1)
                    if let high = forecast.daily.temperature_2m_max.first,
                       let low = forecast.daily.temperature_2m_min.first {
                        Text("↑\(Int(high.rounded()))° ↓\(Int(low.rounded()))°").monospacedDigit().fixedSize()
                    }
                }
                .font(.system(size: 10)).foregroundStyle(Palette.muted)
            } else {
                placeholder(symbol: "cloud.sun",
                            text: service.isLoading ? L10n.t("Buscando o clima…", "Fetching the weather…")
                                                    : L10n.t("Clima indisponível", "Weather unavailable"))
            }
        }
    }

    private var agents: some View {
        let monitor = model.agents
        return widget(.agents) {
            if monitor.preferences.isEnabled {
                HStack(alignment: .top, spacing: 10) {
                    NotchMascot(mood: monitor.mood, size: compact ? 28 : 32,
                                animated: !reduceMotion && model.visibility > 0.01 && !model.displaysAsleep)
                        .frame(width: compact ? 28 : 32, height: compact ? 28 : 32)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    if monitor.sessions.count > 0 {
                        Text("\(monitor.sessions.count)")
                            .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(.black)
                            .padding(.horizontal, 7).frame(height: 18)
                            .background(Palette.accent, in: Capsule())
                            .accessibilityLabel(L10n.t("\(monitor.sessions.count) sessões", "\(monitor.sessions.count) sessions"))
                    }
                }
                Spacer(minLength: 0)
                if let session = monitor.sessions.first {
                    Text(session.displayName).font(.system(size: 12, weight: .medium)).lineLimit(1)
                }
                Text(monitor.statusLine).font(.system(size: 10)).foregroundStyle(Palette.muted)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            } else {
                placeholder(symbol: "sparkles", text: L10n.t("Agentes desligados", "Agents are off"))
            }
        }
    }

    private var music: some View {
        let service = model.music
        let track = service.snapshot
        let hasTrack = service.isRunning && track?.title.isEmpty == false
        return widget(.music) {
            if hasTrack, let track {
                HStack(spacing: 10) {
                    Group {
                        if let artwork = service.artwork {
                            Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: "music.note").font(.system(size: 18, weight: .light))
                                .foregroundStyle(Palette.accent)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Color(white: 0.15))
                        }
                    }
                    .frame(width: compact ? 38 : 44, height: compact ? 38 : 44)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    Button { Task { await service.send(.toggle) } } label: {
                        Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(.black)
                            .frame(width: 30, height: 30).background(Palette.accent, in: Circle())
                    }
                    .buttonStyle(.plain).disabled(service.isBusy || !service.isAuthorized)
                    .accessibilityLabel(track.isPlaying ? L10n.t("Pausar música", "Pause music")
                                                        : L10n.t("Reproduzir música", "Play music"))
                }
                Spacer(minLength: 0)
                Text(track.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(track.artist.isEmpty ? service.player.name : track.artist)
                    .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
            } else {
                placeholder(symbol: "headphones", text: L10n.t("Nada tocando", "Nothing playing"))
            }
        }
    }

    /// As notas são o próprio widget: escreve-se ali, sem trocar de aba.
    private var notes: some View {
        VStack(alignment: .leading, spacing: 4) {
            header(.notes)
            ZStack(alignment: .topLeading) {
                if model.note.isEmpty {
                    Text(L10n.t("Anote algo…", "Jot something down…"))
                        .font(.system(size: 12)).foregroundStyle(Palette.muted)
                        .padding(.leading, 5).allowsHitTesting(false)
                }
                TextEditor(text: $model.note)
                    .font(.system(size: 12, design: .rounded))
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel(L10n.t("Notas rápidas", "Quick notes"))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .panelCard(cornerRadius: 16)
    }

    // MARK: Peças

    /// Um widget que abre a aba completa ao clicar.
    private func widget<Content: View>(_ tab: NotchTab, @ViewBuilder content: () -> Content) -> some View {
        Button {
            // Abre a aba crescendo a partir do próprio widget.
            let frame = model.overviewWidgetFrames[tab]
            let size = model.overviewSize
            let anchor = frame.map { UnitPoint(x: $0.midX / max(1, size.width), y: $0.midY / max(1, size.height)) } ?? .center
            model.select(tab, zoomFrom: frame, anchor: anchor)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                header(tab)
                content()
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(WidgetButtonStyle())
        .panelCard(cornerRadius: 16)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(tabPageSpace)) } action: {
            model.overviewWidgetFrames[tab] = $0
        }
        .help(L10n.t("Abrir \(tab.title)", "Open \(tab.title)"))
    }

    private func header(_ tab: NotchTab) -> some View {
        HStack(spacing: 5) {
            Image(systemName: tab.symbol).font(.system(size: 9, weight: .semibold))
            Text(tab.title.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(0.6)
            Spacer(minLength: 0)
            if tab != .notes {
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
            }
        }
        .foregroundStyle(Palette.muted)
        .padding(.bottom, 4)
        .accessibilityHidden(tab != .notes)
    }

    private func placeholder(symbol: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 0)
            Image(systemName: symbol).font(.system(size: 20, weight: .light)).foregroundStyle(Palette.accent)
            Text(text).font(.system(size: 11)).foregroundStyle(Palette.muted).lineLimit(2)
        }
    }
}

/// Um leve afundar ao clicar, como os widgets do sistema.
private struct WidgetButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
