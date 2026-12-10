import NimboCore
import SwiftUI

extension OverviewWidgetKind {
    /// A aba completa que o widget abre.
    var tab: NotchTab {
        switch self {
        case .weather: .weather
        case .calendar: .calendar
        case .agents: .agents
        case .music: .music
        case .notes: .notes
        case .focus: .focus
        }
    }
    var title: String { tab.title }
    var symbol: String { tab.symbol }
}

extension WidgetSpan {
    var title: String {
        switch (columns, rows) {
        case (1, 1): L10n.t("Pequeno", "Small")
        case (2, 1): L10n.t("Largo", "Wide")
        case (2, 2): L10n.t("Grande", "Large")
        case (4, 1): L10n.t("Faixa", "Extra Wide")
        case (4, 2): L10n.t("Extra grande", "Extra Large")
        default: "\(columns) × \(rows)"
        }
    }
}

/// Alturas de linha das fontes usadas nos widgets, para decidir o que cabe sem medir.
private enum Line {
    static let h9: CGFloat = 11
    static let h10: CGFloat = 12
    static let h11: CGFloat = 13.5
    static let h12: CGFloat = 15
}

/// Moldura comum dos widgets: cabeçalho (some quando falta altura) e o conteúdo no tamanho exato
/// que sobra, recortado pelo cartão. Cada conteúdo escolhe o que mostrar por esse tamanho.
struct WidgetFrame<Content: View>: View {
    let kind: OverviewWidgetKind
    let size: CGSize
    @ViewBuilder var content: (CGSize) -> Content

    static func padding(for size: CGSize) -> CGFloat { size.width < 130 || size.height < 84 ? 9 : 12 }
    static func showsHeader(_ size: CGSize) -> Bool { size.height >= 78 }
    static var headerHeight: CGFloat { 17 }

    var body: some View {
        let padding = Self.padding(for: size)
        let header = Self.showsHeader(size)
        let inner = CGSize(width: max(0, size.width - padding * 2),
                           height: max(0, size.height - padding * 2 - (header ? Self.headerHeight : 0)))
        VStack(alignment: .leading, spacing: 0) {
            if header {
                // O mais completo que couber na largura: ícone, título e seta; sem a seta; só o
                // título; só o ícone. O título nunca aparece cortado.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        symbol
                        title
                        Spacer(minLength: 4)
                        if kind != .notes { chevron }
                    }
                    HStack(spacing: 5) { symbol; title; Spacer(minLength: 0) }
                    HStack(spacing: 0) { title; Spacer(minLength: 0) }
                    HStack(spacing: 0) { symbol; Spacer(minLength: 0) }
                }
                .foregroundStyle(Palette.muted)
                .frame(height: Self.headerHeight, alignment: .top)
                .accessibilityHidden(true)
            }
            content(inner).frame(width: inner.width, height: inner.height, alignment: .topLeading)
        }
        .padding(padding)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .panelCard(cornerRadius: 16)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var symbol: some View { Image(systemName: kind.symbol).font(.system(size: 9, weight: .semibold)) }
    private var title: some View {
        Text(kind.title.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(0.6).fixedSize()
    }
    private var chevron: some View { Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold)) }
}

/// Estado vazio de um widget: ícone e uma frase, o que couber.
struct WidgetPlaceholder: View {
    let symbol: String
    let text: String
    let size: CGSize

    var body: some View {
        // Ícone e frase inteira; sem altura para os dois, só a frase; por último, a frase cortada.
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: symbol).font(.system(size: 18, weight: .light)).foregroundStyle(Palette.accent)
                message.fixedSize(horizontal: false, vertical: true)
            }
            message.fixedSize(horizontal: false, vertical: true)
            message.lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }

    private var message: some View {
        Text(text).font(.system(size: 11)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Clima

struct WeatherWidget: View {
    var weather: WeatherService
    let size: CGSize

    var body: some View {
        if let forecast = weather.forecast {
            if size.width >= 260 { wide(forecast) } else { stacked(forecast) }
        } else {
            WidgetPlaceholder(symbol: "cloud.sun",
                              text: weather.isLoading ? L10n.t("Buscando o clima…", "Fetching the weather…")
                                                      : L10n.t("Clima indisponível", "Weather unavailable"),
                              size: size)
        }
    }

    private var hourFormat: Date.FormatStyle {
        var format = Date.FormatStyle().hour(.twoDigits(amPM: .omitted))
        if let zone = weather.location.timeZone { format.timeZone = zone }
        return format
    }

    private static let hourHeight: CGFloat = 42
    private static let hourWidth: CGFloat = 36

    /// Temperatura e condição em cima; as próximas horas embaixo quando sobra altura.
    private func stacked(_ forecast: WeatherForecast) -> some View {
        let temperature = min(size.width < 150 ? 28 : 32, max(18, size.height * 0.42))
        let rest = size.height - temperature * 1.2 - 2
        let showsCondition = rest >= Line.h11
        let showsCity = rest >= Line.h11 + Line.h10 + 2
        let hoursRoom = rest - (showsCondition ? Line.h11 : 0) - (showsCity ? Line.h10 + 2 : 0) - 6
        let hours = hoursRoom >= Self.hourHeight
            ? min(6, WidgetSizeClass.fittingCount(available: size.width, rowHeight: Self.hourWidth, spacing: 4)) : 0
        return VStack(alignment: .leading, spacing: 2) {
            current(forecast, temperature: temperature)
            if showsCondition {
                Text(forecast.condition.label).font(.system(size: 11)).lineLimit(1)
            }
            if showsCity { cityLine(forecast) }
            if hours > 0 {
                Spacer(minLength: 0)
                hoursRow(forecast, count: hours)
            }
        }
    }

    /// Faixa larga: o agora à esquerda, as próximas horas que couberem à direita.
    private func wide(_ forecast: WeatherForecast) -> some View {
        let temperature = min(34, max(18, size.height * 0.42))
        let main = min(180, size.width * 0.45)
        let hours = size.height >= Self.hourHeight
            ? min(8, WidgetSizeClass.fittingCount(available: size.width - main - 12, rowHeight: Self.hourWidth, spacing: 4)) : 0
        let rest = size.height - temperature * 1.2 - 2
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                current(forecast, temperature: temperature)
                if rest >= Line.h11 { Text(forecast.condition.label).font(.system(size: 11)).lineLimit(1) }
                if rest >= Line.h11 + Line.h10 + 2 { cityLine(forecast) }
            }
            .frame(width: main, alignment: .leading)
            if hours > 0 { hoursRow(forecast, count: hours) }
        }
        .frame(maxHeight: .infinity)
    }

    private func current(_ forecast: WeatherForecast, temperature: CGFloat) -> some View {
        HStack(spacing: 6) {
            Image(systemName: forecast.condition.symbol).symbolRenderingMode(.hierarchical)
                .font(.system(size: temperature * 0.8, weight: .light)).foregroundStyle(Palette.accent)
            Text("\(Int(forecast.current.temperature_2m.rounded()))°")
                .font(.system(size: temperature, weight: .light, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.t("\(Int(forecast.current.temperature_2m.rounded())) graus, \(forecast.condition.label)",
                                   "\(Int(forecast.current.temperature_2m.rounded())) degrees, \(forecast.condition.label)"))
    }

    private func cityLine(_ forecast: WeatherForecast) -> some View {
        HStack(spacing: 6) {
            Text(weather.location.name).lineLimit(1)
            if let high = forecast.daily.temperature_2m_max.first, let low = forecast.daily.temperature_2m_min.first {
                Text("↑\(Int(high.rounded()))° ↓\(Int(low.rounded()))°").monospacedDigit().fixedSize()
            }
        }
        .font(.system(size: 10)).foregroundStyle(Palette.muted)
    }

    private func hoursRow(_ forecast: WeatherForecast, count: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(forecast.nextHours(after: Date(), limit: count)) { hour in
                VStack(spacing: 2) {
                    Text(hour.time, format: hourFormat).font(.system(size: 9)).foregroundStyle(Palette.muted)
                    Image(systemName: hour.condition.symbol).symbolRenderingMode(.hierarchical)
                        .font(.system(size: 13)).foregroundStyle(Palette.accent).frame(height: 15)
                    Text("\(Int(hour.temperature.rounded()))°").font(.system(size: 11, weight: .medium)).monospacedDigit()
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(height: Self.hourHeight)
    }
}

// MARK: - Calendário

struct CalendarWidget: View {
    var service: CalendarService
    let size: CGSize

    var body: some View {
        if service.access == .granted {
            TimelineView(.everyMinute) { context in
                agenda(now: context.date, calendar: nimboCalendar())
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Spacer(minLength: 0)
                if size.height >= 58 {
                    Image(systemName: "calendar").font(.system(size: 18, weight: .light)).foregroundStyle(Palette.accent)
                }
                if size.height >= 44 {
                    Text(L10n.t("Veja seus próximos eventos", "See what's next")).font(.system(size: 11))
                        .foregroundStyle(Palette.muted).lineLimit(size.width < 150 ? 2 : 1)
                }
                CalendarConnectButton(service: service, small: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    @ViewBuilder private func agenda(now: Date, calendar: Calendar) -> some View {
        // No espaço de um widget, o próximo compromisso com horário vale mais que o de dia todo.
        let upcoming = service.upcoming(now: now, calendar: calendar)
        let events = upcoming.filter { !$0.isAllDay } + upcoming.filter(\.isAllDay)
        if size.width < 150 {
            narrow(events, now: now, calendar: calendar)
        } else {
            let dated = size.width >= 300 && size.height >= 56
            HStack(alignment: .top, spacing: 10) {
                if dated {
                    dateBlock(now: now, calendar: calendar).frame(width: 46)
                    Rectangle().fill(Palette.line).frame(width: 1)
                }
                list(events, now: now, calendar: calendar, width: size.width - (dated ? 67 : 0))
            }
        }
    }

    /// Dia e semana; o próximo evento embaixo, o quanto couber.
    private func narrow(_ events: [CalendarEvent], now: Date, calendar: Calendar) -> some View {
        let day = min(26, max(16, size.height * 0.34))
        let rest = size.height - day * 1.2 - 2
        let next = events.first { !$0.isAllDay } ?? events.first
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(calendar.component(.day, from: now))")
                    .font(.system(size: day, weight: .light, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Palette.accent)
                Text(weekday(now, calendar: calendar)).font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
            if let next {
                if rest >= Line.h11 {
                    Text(next.title).font(.system(size: 11, weight: .medium))
                        .lineLimit(rest >= Line.h11 * 2 + Line.h10 ? 2 : 1)
                }
                if rest >= Line.h11 + Line.h10 + 2 {
                    Text(CalendarAgenda.relativeLabel(for: next, now: now, calendar: calendar,
                                                      locale: calendar.locale ?? .current))
                        .font(.system(size: 10, weight: .medium)).monospacedDigit()
                        .foregroundStyle(next.isOngoing(at: now) || next.start.timeIntervalSince(now) < 3600 ? Palette.accent : Palette.muted)
                        .lineLimit(1)
                }
            } else if rest >= Line.h11 {
                Text(L10n.t("Nada pela frente", "Nothing ahead")).font(.system(size: 11)).foregroundStyle(Palette.muted).lineLimit(1)
            }
        }
    }

    private func dateBlock(now: Date, calendar: Calendar) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(weekday(now, calendar: calendar)).font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.accent)
            Text("\(calendar.component(.day, from: now))").font(.system(size: 28, weight: .light, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }

    /// Os próximos eventos que couberem, com duas linhas cada quando há altura, em colunas quando
    /// há largura; o resto contado.
    @ViewBuilder private func list(_ events: [CalendarEvent], now: Date, calendar: Calendar, width: CGFloat) -> some View {
        if events.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("Nada pela frente", "Nothing ahead")).font(.system(size: 12, weight: .medium)).lineLimit(1)
                if size.height >= Line.h12 + Line.h10 + 2 {
                    Text(service.hasVisibleCalendars ? L10n.t("Agenda livre esta semana.", "A clear week.")
                                                     : L10n.t("Nenhum calendário visível.", "No visible calendars."))
                        .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            let columns = max(1, min(3, Int(width / 190)))
            let fit = CalendarAgenda.fit(count: events.count, height: size.height, columns: columns,
                                         fullRow: CalendarEventRow.fullHeight, compactRow: CalendarEventRow.compactHeight)
            let full = fit.full, perColumn = max(1, fit.perColumn), shown = fit.shown
            let visible = Array(events.prefix(shown))
            HStack(alignment: .top, spacing: 12) {
                ForEach(0..<columns, id: \.self) { column in
                    let slice = visible.dropFirst(column * perColumn).prefix(perColumn)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(slice) { event in
                            CalendarEventRow(event: event, now: now, calendar: calendar, full: full, service: service,
                                             interactive: false, showsDay: true)
                        }
                        if fit.showsMore, column == columns - 1 {
                            Text(L10n.t("+\(events.count - shown) mais", "+\(events.count - shown) more"))
                                .font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.muted)
                                .frame(height: 14)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func weekday(_ date: Date, calendar: Calendar) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).locale(calendar.locale ?? .current))
            .replacingOccurrences(of: ".", with: "").uppercased()
    }
}

// MARK: - Agentes

struct AgentsWidget: View {
    var model: AppModel
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let monitor = model.agents
        if monitor.preferences.isEnabled {
            let mascot = min(32, max(18, size.height * 0.42))
            let rest = size.height - mascot - 2
            let showsName = rest >= Line.h12 && monitor.sessions.first != nil
            let statusRoom = rest - (showsName ? Line.h12 + 2 : 0)
            let listRoom = statusRoom - Line.h10 * 2 - 8
            let sessions = size.height >= 150
                ? min(monitor.sessions.count, WidgetSizeClass.fittingCount(available: listRoom, rowHeight: 16, spacing: 2)) : 0
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top, spacing: 8) {
                    NotchMascot(mood: monitor.mood, size: mascot,
                                animated: !reduceMotion && model.visibility > 0.01 && !model.displaysAsleep)
                        .frame(width: mascot, height: mascot)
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
                if sessions > 0 {
                    ForEach(monitor.sessions.prefix(sessions)) { session in
                        HStack(spacing: 5) {
                            Circle().fill(Palette.accent).frame(width: 5, height: 5)
                            Text(session.displayName).font(.system(size: 11, weight: .medium)).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(session.activity.label).font(.system(size: 9)).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        .frame(height: 16)
                    }
                } else if showsName, let session = monitor.sessions.first {
                    Text(session.displayName).font(.system(size: 12, weight: .medium)).lineLimit(1)
                }
                if statusRoom >= Line.h10 {
                    Text(monitor.statusLine).font(.system(size: 10)).foregroundStyle(Palette.muted)
                        .lineLimit(statusRoom >= Line.h10 * 2 ? 2 : 1)
                }
            }
        } else {
            WidgetPlaceholder(symbol: "sparkles", text: L10n.t("Agentes desligados", "Agents are off"), size: size)
        }
    }
}

// MARK: - Música

struct MusicWidget: View {
    var music: MusicService
    let size: CGSize

    var body: some View {
        let track = music.snapshot
        if music.isRunning, let track, !track.title.isEmpty {
            if size.width < 150 && size.width >= size.height * 1.8 { compactRow(track) }
            else if size.width < 150 { narrow(track) }
            else if size.height >= 140 { tall(track) }
            else { row(track) }
        } else {
            WidgetPlaceholder(symbol: "headphones", text: L10n.t("Nada tocando", "Nothing playing"), size: size)
        }
    }

    /// Capa quadrada com o play no canto; o título embaixo se couber.
    private func narrow(_ track: MusicSnapshot) -> some View {
        // A capa cede altura para o título (e o artista) sempre que sobra uma capa de 40 pt.
        let showsTitle = size.height >= 40 + Line.h11 + 2
        let showsArtist = showsTitle && size.height >= 40 + Line.h11 + Line.h10 + 4
        let text = showsTitle ? Line.h11 + 2 + (showsArtist ? Line.h10 + 2 : 0) : 0
        let side = max(0, min(size.width, size.height - text))
        return VStack(alignment: .leading, spacing: 2) {
            artwork(side: side)
                .overlay(alignment: .bottomTrailing) { playButton(track, diameter: min(28, max(20, side * 0.4))).padding(3) }
            if showsTitle {
                Text(track.title).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
            if showsArtist {
                Text(track.artist.isEmpty ? music.player.name : track.artist)
                    .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
            }
        }
    }

    /// Pequeno e baixo: capa e play lado a lado, sem cobrir a capa.
    private func compactRow(_ track: MusicSnapshot) -> some View {
        HStack(spacing: 8) {
            artwork(side: size.height)
            Spacer(minLength: 0)
            playButton(track, diameter: min(30, max(20, size.height * 0.8)))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(track.artist.isEmpty ? track.title : "\(track.title), \(track.artist)")
    }

    /// Capa, título e artista lado a lado, com os controles à direita.
    private func row(_ track: MusicSnapshot) -> some View {
        let side = min(56, size.height)
        let skips = size.width >= 320
        return HStack(spacing: 10) {
            artwork(side: side)
            titles(track, artist: size.height >= Line.h12 + Line.h10 + 2)
            Spacer(minLength: 0)
            if skips { skipButton(.previous, symbol: "backward.end.fill", label: L10n.t("Faixa anterior", "Previous track")) }
            playButton(track, diameter: min(32, max(24, size.height * 0.5)))
            if skips { skipButton(.next, symbol: "forward.end.fill", label: L10n.t("Próxima faixa", "Next track")) }
        }
        .frame(maxHeight: .infinity)
    }

    /// Alto: capa e títulos em cima, controles centrados embaixo.
    private func tall(_ track: MusicSnapshot) -> some View {
        let side = min(72, size.height - 50)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                artwork(side: side)
                titles(track, artist: true)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            HStack(spacing: 22) {
                skipButton(.previous, symbol: "backward.end.fill", label: L10n.t("Faixa anterior", "Previous track"))
                playButton(track, diameter: 36)
                skipButton(.next, symbol: "forward.end.fill", label: L10n.t("Próxima faixa", "Next track"))
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func titles(_ track: MusicSnapshot, artist: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(track.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
            if artist {
                Text(track.artist.isEmpty ? music.player.name : track.artist)
                    .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
            }
        }
    }

    private func artwork(side: CGFloat) -> some View {
        Group {
            if let artwork = music.artwork {
                Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note").font(.system(size: max(12, side * 0.35), weight: .light))
                    .foregroundStyle(Palette.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(white: 0.15))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: min(10, side * 0.2), style: .continuous))
        .accessibilityHidden(true)
    }

    private func playButton(_ track: MusicSnapshot, diameter: CGFloat) -> some View {
        Button { Task { await music.send(.toggle) } } label: {
            Image(systemName: track.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: diameter * 0.42, weight: .semibold)).foregroundStyle(.black)
                .frame(width: diameter, height: diameter).background(Palette.accent, in: Circle())
        }
        .buttonStyle(.plain).disabled(music.isBusy || !music.isAuthorized)
        .accessibilityLabel(track.isPlaying ? L10n.t("Pausar música", "Pause music") : L10n.t("Reproduzir música", "Play music"))
    }

    private func skipButton(_ command: PlaybackCommand, symbol: String, label: String) -> some View {
        Button { Task { await music.send(command) } } label: {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(music.isBusy || !music.isAuthorized)
        .accessibilityLabel(label).help(label)
    }
}

// MARK: - Notas

/// As notas são o próprio widget: escreve-se ali, sem trocar de aba.
struct NotesWidget: View {
    @Bindable var model: AppModel
    let size: CGSize

    var body: some View {
        let font: CGFloat = size.width < 150 ? 11 : 12
        ZStack(alignment: .topLeading) {
            if model.note.isEmpty {
                Text(L10n.t("Anote algo…", "Jot something down…"))
                    .font(.system(size: font)).foregroundStyle(Palette.muted)
                    .padding(.leading, 5).padding(.top, 1).allowsHitTesting(false)
            }
            NimboTextEditor(text: $model.note, fontSize: font,
                            accessibilityLabel: L10n.t("Notas rápidas", "Quick notes"))
        }
    }
}

// MARK: - Foco

struct FocusWidget: View {
    var timer: FocusTimer
    let size: CGSize

    var body: some View {
        let narrow = size.width < 150
        let time = narrow ? min(size.width * 0.3, size.height * 0.34, 44) : min(34, max(16, size.height * 0.45))
        let button = min(30, max(22, size.height * 0.36))
        let rest = size.height - time * 1.2
        Group {
            if narrow {
                VStack(alignment: .leading, spacing: 4) {
                    timeText(max(16, time))
                    if rest - button >= Line.h10 + 12 {
                        Text(timer.statusText).font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    HStack {
                        if rest - button >= 4 {
                            ProgressView(value: timer.progress).tint(Palette.accent).scaleEffect(x: 1, y: 0.6)
                        }
                        Spacer(minLength: 0)
                        playButton(button)
                    }
                }
            } else {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        timeText(time)
                        if rest >= Line.h10 {
                            Text(timer.statusText).font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        if rest >= Line.h10 + 10 {
                            ProgressView(value: timer.progress).tint(Palette.accent).scaleEffect(x: 1, y: 0.6)
                        }
                    }
                    Spacer(minLength: 0)
                    playButton(min(36, button + 4))
                }
                .frame(maxHeight: .infinity)
            }
        }
    }

    private func timeText(_ size: CGFloat) -> some View {
        Text(timer.display)
            .font(.system(size: size, weight: .light, design: .rounded)).monospacedDigit()
            .foregroundStyle(Palette.accent).lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityLabel(L10n.t("Tempo restante: \(timer.display)", "Time remaining: \(timer.display)"))
    }

    private func playButton(_ diameter: CGFloat) -> some View {
        Button { timer.toggle() } label: {
            Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                .font(.system(size: diameter * 0.42, weight: .semibold)).foregroundStyle(.black)
                .frame(width: diameter, height: diameter).background(Palette.accent, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(timer.isRunning ? L10n.t("Pausar foco", "Pause focus") : L10n.t("Iniciar foco", "Start focus"))
    }
}
