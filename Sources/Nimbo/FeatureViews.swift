import SwiftUI
import NimboCore

private struct PanelSurfaceOpacityKey: EnvironmentKey { static let defaultValue = 1.0 }
extension EnvironmentValues {
    var panelSurfaceOpacity: Double {
        get { self[PanelSurfaceOpacityKey.self] }
        set { self[PanelSurfaceOpacityKey.self] = newValue }
    }
}
private struct PanelCard: ViewModifier {
    @Environment(\.panelSurfaceOpacity) private var opacity
    let radius: CGFloat
    func body(content: Content) -> some View {
        content.background(Palette.card.opacity(opacity), in: RoundedRectangle(cornerRadius: radius))
    }
}
extension View {
    func panelCard(cornerRadius: CGFloat) -> some View { modifier(PanelCard(radius: cornerRadius)) }
}

struct WeatherView: View {
    var weather: WeatherService
    var compact = false
    private var hourFormat: Date.FormatStyle {
        var format = Date.FormatStyle().hour(.twoDigits(amPM: .omitted))
        format.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return format
    }

    var body: some View {
        VStack(spacing: compact ? 8 : 10) {
            if let forecast = weather.forecast {
                HStack(alignment: .center, spacing: 18) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Text(WeatherService.city).font(.system(size: 14, weight: .semibold))
                            Text("· SP").font(.system(size: 11)).foregroundStyle(Palette.muted)
                        }
                        HStack(spacing: compact ? 8 : 12) {
                            Image(systemName: forecast.condition.symbol)
                                .symbolRenderingMode(.hierarchical).font(.system(size: compact ? 26 : 30, weight: .light))
                                .foregroundStyle(Palette.mint).frame(width: compact ? 32 : 40)
                            Text("\(Int(forecast.current.temperature_2m.rounded()))°")
                                .font(.system(size: compact ? 36 : 42, weight: .light, design: .rounded)).monospacedDigit().fixedSize()
                            VStack(alignment: .leading, spacing: 4) {
                                Text(forecast.condition.label).font(.system(size: compact ? 11 : 12)).lineLimit(2)
                                Text("Sensação de \(Int(forecast.current.apparent_temperature.rounded()))°")
                                    .font(.system(size: 10)).foregroundStyle(Palette.muted)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 8) {
                        if let high = forecast.daily.temperature_2m_max.first, let low = forecast.daily.temperature_2m_min.first {
                            Text("↑ \(Int(high.rounded()))°  ↓ \(Int(low.rounded()))°").font(.system(size: 11)).monospacedDigit()
                        }
                        Label("\(Int(forecast.daily.precipitation_probability_max.first ?? 0))%", systemImage: "drop")
                            .font(.system(size: 10)).foregroundStyle(Palette.muted)
                        refreshButton
                    }
                }
                .padding(.horizontal, compact ? 12 : 14).padding(.vertical, compact ? 8 : 10)
                .frame(maxWidth: .infinity).panelCard(cornerRadius: 14)

                HStack(spacing: 8) {
                    ForEach(forecast.nextHours(after: Date())) { hour in
                        VStack(spacing: 5) {
                            Text(hour.time, format: hourFormat)
                                .font(.system(size: 10)).foregroundStyle(Palette.muted)
                            Image(systemName: hour.condition.symbol).symbolRenderingMode(.hierarchical)
                                .font(.system(size: 16)).foregroundStyle(Palette.mint)
                            Text("\(Int(hour.temperature.rounded()))°").font(.system(size: 12, weight: .medium)).monospacedDigit()
                            Text("\(Int(hour.rainProbability))% chuva").font(.system(size: 9)).foregroundStyle(Palette.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxHeight: .infinity)
            } else {
                Spacer()
                if weather.isLoading { ProgressView().controlSize(.small) }
                Label(weather.isLoading ? "Buscando o clima de Campinas…" : "Clima indisponível", systemImage: "cloud.sun")
                    .foregroundStyle(Palette.muted)
                if !weather.isLoading { Button("Tentar novamente") { Task { await weather.refresh(force: true) } }.buttonStyle(.plain).foregroundStyle(Palette.mint) }
                Spacer()
            }
            HStack(spacing: 5) {
                if let error = weather.error {
                    Text(error).foregroundStyle(.orange)
                } else if let updated = weather.updatedAt {
                    Text("Atualizado \(updated.formatted(date: .omitted, time: .shortened))").foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                Link("Open-Meteo ↗", destination: URL(string: "https://open-meteo.com/")!).foregroundStyle(Palette.mint)
            }
            .font(.system(size: 9))
        }
    }

    private var refreshButton: some View {
        Button { Task { await weather.refresh(force: true) } } label: {
            if weather.isLoading { ProgressView().controlSize(.mini) }
            else { Image(systemName: "arrow.clockwise").font(.system(size: 11)).frame(width: 22, height: 22) }
        }
        .buttonStyle(.plain).disabled(weather.isLoading)
        .accessibilityLabel("Atualizar clima")
        .help("Atualizar clima de Campinas")
    }
}

struct MusicView: View {
    var music: MusicService

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Sua trilha sonora").font(.system(size: 13, weight: .medium))
                Spacer()
                Picker("Player", selection: Binding(get: { music.player }, set: { music.select($0) })) {
                    ForEach(MusicPlayer.allCases) { player in Text(player.name).tag(player) }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 215).disabled(music.isBusy)
            }
            if music.isAuthorized && music.isRunning {
                HStack(spacing: 14) {
                    Image(systemName: "music.note").font(.system(size: 30, weight: .light))
                        .foregroundStyle(Palette.mint).frame(width: 66, height: 66).panelCard(cornerRadius: 14)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(music.snapshot?.title.isEmpty == false ? music.snapshot!.title : "Escolha uma faixa no \(music.player.name)")
                            .font(.system(size: 16, weight: .medium)).lineLimit(1).truncationMode(.tail)
                        Text(music.snapshot?.artist ?? music.player.name).font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 28) {
                    playbackButton(.previous, symbol: "backward.end.fill", label: "Faixa anterior")
                    playbackButton(.toggle, symbol: music.snapshot?.isPlaying == true ? "pause.fill" : "play.fill",
                                   label: music.snapshot?.isPlaying == true ? "Pausar música" : "Reproduzir música", primary: true)
                    playbackButton(.next, symbol: "forward.end.fill", label: "Próxima faixa")
                }
                if let track = music.snapshot, track.duration > 0 {
                    HStack(spacing: 10) {
                        Text(MusicSnapshot.timestamp(track.position))
                        ProgressView(value: track.progress).tint(Palette.mint)
                        Text(MusicSnapshot.timestamp(track.duration))
                    }
                    .font(.system(size: 9)).monospacedDigit().foregroundStyle(Palette.muted)
                }
            } else {
                Spacer(minLength: 0)
                HStack(spacing: 16) {
                    Image(systemName: "headphones").font(.system(size: 30, weight: .light)).foregroundStyle(Palette.mint)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(music.isRunning ? "Conecte seu player" : "Abra o \(music.player.name)").font(.system(size: 15, weight: .medium))
                        Text("Veja a faixa atual e controle a reprodução aqui.").font(.system(size: 11)).foregroundStyle(Palette.muted)
                    }
                }
                Button {
                    if music.isRunning { Task { await music.connect() } } else { music.openPlayer() }
                } label: {
                    HStack(spacing: 8) {
                        if music.isBusy { ProgressView().controlSize(.mini) }
                        Text(music.isRunning ? "Conectar \(music.player.name)" : "Abrir \(music.player.name)")
                    }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.black)
                    .padding(.horizontal, 16).frame(height: 32)
                    .background(Palette.mint, in: Capsule())
                }
                .buttonStyle(.plain).disabled(music.isBusy)
                Spacer(minLength: 0)
                Text("O macOS pode pedir permissão para controlar o player.").font(.system(size: 10)).foregroundStyle(Palette.muted)
            }
            if let message = music.message { Text(message).font(.system(size: 10)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func playbackButton(_ command: PlaybackCommand, symbol: String, label: String, primary: Bool = false) -> some View {
        Button { Task { await music.send(command) } } label: {
            Image(systemName: symbol).font(.system(size: primary ? 18 : 15, weight: .semibold))
                .foregroundStyle(primary ? .black : .white).frame(width: primary ? 44 : 32, height: primary ? 44 : 32)
                .background(primary ? Palette.mint : .clear, in: Circle())
        }
        .buttonStyle(.plain).disabled(music.isBusy).accessibilityLabel(label).help(label)
    }
}

struct AppearanceView: View {
    @Bindable var settings: AppearanceSettings
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Aparência").font(.system(size: 15, weight: .medium))
                Spacer()
                Button("Restaurar") { settings.restore() }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Palette.mint)
            }
            dimensionSlider("Largura", value: $settings.expandedWidth, range: NotchGeometry.widthRange)
            dimensionSlider("Altura", value: $settings.expandedHeight, range: NotchGeometry.heightRange)
            Button("Tamanho padrão") { settings.restoreDimensions() }
                .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Palette.mint)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Divider().overlay(Palette.line)
            opacitySlider("Painel aberto", value: $settings.expandedOpacity)
            opacitySlider("Notch retraída", value: $settings.collapsedOpacity)
            Text(reduceTransparency ? "O macOS está com Reduzir Transparência ativo. Suas preferências serão aplicadas ao desativá-lo." : "Dimensões e opacidades são salvas automaticamente. O conteúdo se adapta ao espaço disponível.")
                .font(.system(size: 10)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14).panelCard(cornerRadius: 14)
    }

    private func dimensionSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(spacing: 7) {
            HStack {
                Text(title).font(.system(size: 12))
                Spacer()
                Text("\(Int(value.wrappedValue.rounded())) pt")
                    .font(.system(size: 11)).monospacedDigit().foregroundStyle(Palette.muted)
            }
            Slider(value: value, in: range).tint(Palette.mint).accessibilityLabel("\(title) do painel aberto")
        }
    }

    private func opacitySlider(_ title: String, value: Binding<Double>) -> some View {
        VStack(spacing: 7) {
            HStack {
                Text(title).font(.system(size: 12))
                Spacer()
                Text("\(Int((value.wrappedValue * 100).rounded()))%")
                    .font(.system(size: 11)).monospacedDigit().foregroundStyle(Palette.muted)
            }
            Slider(value: value, in: 0...1).tint(Palette.mint).accessibilityLabel("Opacidade: \(title)")
        }
    }
}
