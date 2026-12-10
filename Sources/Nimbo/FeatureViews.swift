import SwiftUI
import NimboCore

struct WeatherView: View {
    var weather: WeatherService
    var compact = false
    @Environment(\.notchPageSize) private var size

    /// As próximas horas: inteiras, sem a chance de chuva, numa faixa de uma linha ou nada.
    private enum Hours { case full, brief, strip, hidden }
    private var hours: Hours {
        if size.height >= (compact ? 176 : 194) { return .full }
        if size.height >= (compact ? 157 : 175) { return .brief }
        if size.height >= (compact ? 132 : 152) { return .strip }
        return .hidden
    }
    private var hourFormat: Date.FormatStyle {
        var format = Date.FormatStyle().hour(.twoDigits(amPM: .omitted))
        // Horas no fuso da cidade, como a previsão.
        if let zone = weather.location.timeZone { format.timeZone = zone }
        return format
    }

    var body: some View {
        VStack(spacing: compact ? 8 : 10) {
            if let forecast = weather.forecast {
                HStack(alignment: .center, spacing: 18) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Text(weather.location.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                            if let region = weather.location.region, region != weather.location.name {
                                Text("· \(region)").font(.system(size: 11)).foregroundStyle(Palette.muted).lineLimit(1)
                            }
                        }
                        HStack(spacing: compact ? 8 : 12) {
                            Image(systemName: forecast.condition.symbol)
                                .symbolRenderingMode(.hierarchical).font(.system(size: compact ? 26 : 30, weight: .light))
                                .foregroundStyle(Palette.accent).frame(width: compact ? 32 : 40)
                            Text("\(Int(forecast.current.temperature_2m.rounded()))°")
                                .font(.system(size: compact ? 36 : 42, weight: .light, design: .rounded)).monospacedDigit().fixedSize()
                            VStack(alignment: .leading, spacing: 4) {
                                Text(forecast.condition.label).font(.system(size: compact ? 11 : 12)).lineLimit(2)
                                Text(L10n.t("Sensação de \(Int(forecast.current.apparent_temperature.rounded()))°", "Feels like \(Int(forecast.current.apparent_temperature.rounded()))°"))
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

                if hours == .hidden {
                    Spacer(minLength: 0)
                } else if hours == .strip {
                    HStack(spacing: 0) {
                        ForEach(forecast.nextHours(after: Date())) { hour in
                            HStack(spacing: 4) {
                                Text(hour.time, format: hourFormat).foregroundStyle(Palette.muted)
                                Image(systemName: hour.condition.symbol).symbolRenderingMode(.hierarchical)
                                    .foregroundStyle(Palette.accent)
                                Text("\(Int(hour.temperature.rounded()))°").monospacedDigit()
                            }
                            .font(.system(size: 10, weight: .medium))
                            .frame(maxWidth: .infinity)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .frame(height: 20)
                    Spacer(minLength: 0)
                } else {
                HStack(spacing: 8) {
                    ForEach(forecast.nextHours(after: Date())) { hour in
                        VStack(spacing: 5) {
                            Text(hour.time, format: hourFormat)
                                .font(.system(size: 10)).foregroundStyle(Palette.muted)
                            Image(systemName: hour.condition.symbol).symbolRenderingMode(.hierarchical)
                                .font(.system(size: 16)).foregroundStyle(Palette.accent)
                            Text("\(Int(hour.temperature.rounded()))°").font(.system(size: 12, weight: .medium)).monospacedDigit()
                            if hours == .full {
                                Text(L10n.t("\(Int(hour.rainProbability))% chuva", "\(Int(hour.rainProbability))% rain")).font(.system(size: 9)).foregroundStyle(Palette.muted)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxHeight: .infinity)
                }
            } else {
                Spacer()
                if weather.isLoading { ProgressView().controlSize(.small) }
                Label(weather.isLoading ? L10n.t("Buscando o clima de \(weather.location.name)…", "Fetching the weather for \(weather.location.name)…") : L10n.t("Clima indisponível", "Weather unavailable"), systemImage: "cloud.sun")
                    .foregroundStyle(Palette.muted)
                if !weather.isLoading { Button(L10n.t("Tentar novamente", "Try again")) { Task { await weather.refresh(force: true) } }.buttonStyle(.plain).foregroundStyle(Palette.accent) }
                Spacer()
            }
            HStack(spacing: 5) {
                if let error = weather.error {
                    Text(error).foregroundStyle(.orange)
                } else if let updated = weather.updatedAt {
                    Text(L10n.t("Atualizado \(updated.formatted(date: .omitted, time: .shortened))", "Updated \(updated.formatted(date: .omitted, time: .shortened))")).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 0)
                Link("Open-Meteo ↗", destination: URL(string: "https://open-meteo.com/")!).foregroundStyle(Palette.accent)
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
        .accessibilityLabel(L10n.t("Atualizar clima", "Refresh weather"))
        .help(L10n.t("Atualizar clima de \(weather.location.name)", "Refresh the weather for \(weather.location.name)"))
    }
}

struct MusicView: View {
    var music: MusicService
    @Environment(\.notchPageSize) private var size

    /// Sem altura para tudo, o título da aba sai e o "Abrir player" vira um ícone ao lado da capa.
    private var short: Bool { size.height < 184 }
    private var artworkSide: CGFloat { short ? (size.height < 150 ? 48 : 54) : 66 }

    var body: some View {
        VStack(spacing: short ? 8 : 12) {
            if !short {
                HStack {
                    Text(L10n.t("Sua trilha sonora", "Your soundtrack")).font(.system(size: 13, weight: .medium))
                    Spacer()
                    if music.isRunning {
                        Button { music.openPlayer() } label: {
                            HStack(spacing: 4) {
                                Text(L10n.t("Abrir \(music.player.name)", "Open \(music.player.name)"))
                                Image(systemName: "arrow.up.forward").font(.system(size: 9, weight: .semibold))
                            }
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.accent)
                            .padding(.horizontal, 10).frame(height: 24).panelCard(cornerRadius: 12)
                        }
                        .buttonStyle(.plain).help(L10n.t("Trazer o \(music.player.name) para a frente", "Bring \(music.player.name) to the front"))
                    }
                }
            }
            if music.isRunning && (music.isAuthorized || music.snapshot != nil) {
                HStack(spacing: 14) {
                    Group {
                        if let artwork = music.artwork {
                            Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                                .frame(width: artworkSide, height: artworkSide).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        } else {
                            Image(systemName: "music.note").font(.system(size: artworkSide * 0.45, weight: .light))
                                .foregroundStyle(Palette.accent).frame(width: artworkSide, height: artworkSide).panelCard(cornerRadius: 14)
                        }
                    }
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(music.snapshot?.title.isEmpty == false ? music.snapshot!.title : L10n.t("Escolha uma faixa no \(music.player.name)", "Pick a track in \(music.player.name)"))
                            .font(.system(size: short ? 14 : 16, weight: .medium)).lineLimit(1).truncationMode(.tail)
                        Text(music.snapshot?.artist ?? music.player.name).font(.system(size: 12)).foregroundStyle(Palette.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if short {
                        Button { music.openPlayer() } label: {
                            Image(systemName: "arrow.up.forward.app").font(.system(size: 13)).foregroundStyle(Palette.accent)
                                .frame(width: 26, height: 26).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(L10n.t("Abrir \(music.player.name)", "Open \(music.player.name)"))
                        .accessibilityLabel(L10n.t("Abrir \(music.player.name)", "Open \(music.player.name)"))
                    }
                }
                HStack(spacing: 28) {
                    playbackButton(.previous, symbol: "backward.end.fill", label: L10n.t("Faixa anterior", "Previous track"))
                    playbackButton(.toggle, symbol: music.snapshot?.isPlaying == true ? "pause.fill" : "play.fill",
                                   label: music.snapshot?.isPlaying == true ? L10n.t("Pausar música", "Pause music") : L10n.t("Reproduzir música", "Play music"), primary: true)
                    playbackButton(.next, symbol: "forward.end.fill", label: L10n.t("Próxima faixa", "Next track"))
                }
                if !music.isAuthorized {
                    Button { Task { await music.connect() } } label: {
                        HStack(spacing: 8) {
                            if music.isBusy { ProgressView().controlSize(.mini) }
                            Text(L10n.t("Conectar para controlar", "Connect to control"))
                        }
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.black)
                        .padding(.horizontal, 14).frame(height: 26)
                        .background(Palette.accent, in: Capsule())
                    }
                    .buttonStyle(.plain).disabled(music.isBusy)
                    .help(L10n.t("Autorizar o Nimbo a controlar o \(music.player.name)", "Allow Nimbo to control \(music.player.name)"))
                }
                if music.isAuthorized, let track = music.snapshot, track.duration > 0 {
                    HStack(spacing: 10) {
                        Text(MusicSnapshot.timestamp(track.position))
                        ProgressView(value: track.progress).tint(Palette.accent)
                        Text(MusicSnapshot.timestamp(track.duration))
                    }
                    .font(.system(size: 9)).monospacedDigit().foregroundStyle(Palette.muted)
                }
            } else {
                Spacer(minLength: 0)
                HStack(spacing: 16) {
                    Image(systemName: "headphones").font(.system(size: 30, weight: .light)).foregroundStyle(Palette.accent)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(music.isRunning ? L10n.t("Conecte seu player", "Connect your player") : L10n.t("Abra o \(music.player.name)", "Open \(music.player.name)")).font(.system(size: 15, weight: .medium))
                        Text(L10n.t("Veja a faixa atual e controle a reprodução aqui.", "See the current track and control playback here.")).font(.system(size: 11)).foregroundStyle(Palette.muted)
                    }
                }
                Button {
                    if music.isRunning { Task { await music.connect() } } else { music.openPlayer() }
                } label: {
                    HStack(spacing: 8) {
                        if music.isBusy { ProgressView().controlSize(.mini) }
                        Text(music.isRunning ? L10n.t("Conectar \(music.player.name)", "Connect \(music.player.name)") : L10n.t("Abrir \(music.player.name)", "Open \(music.player.name)"))
                    }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.black)
                    .padding(.horizontal, 16).frame(height: 32)
                    .background(Palette.accent, in: Capsule())
                }
                .buttonStyle(.plain).disabled(music.isBusy)
                Spacer(minLength: 0)
                Text(L10n.t("O macOS pode pedir permissão para controlar o player.", "macOS may ask for permission to control the player.")).font(.system(size: 10)).foregroundStyle(Palette.muted)
            }
            if let message = music.message { Text(message).font(.system(size: 10)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
        }
        .onAppear { music.setVisible(true) }
        .onDisappear { music.setVisible(false) }
    }

    private func playbackButton(_ command: PlaybackCommand, symbol: String, label: String, primary: Bool = false) -> some View {
        let diameter: CGFloat = primary ? (size.height < 150 ? 38 : 44) : 32
        return Button { Task { await music.send(command) } } label: {
            Image(systemName: symbol).font(.system(size: primary ? 18 : 15, weight: .semibold))
                .foregroundStyle(primary ? .black : .white).frame(width: diameter, height: diameter)
                .background(primary ? Palette.accent : .clear, in: Circle())
        }
        .buttonStyle(.plain).disabled(music.isBusy || !music.isAuthorized)
        .accessibilityLabel(label).help(label)
    }
}
