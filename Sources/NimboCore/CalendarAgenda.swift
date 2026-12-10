import Foundation

/// Cor de um calendário, em RGB de 0 a 1.
public struct EventColor: Hashable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

/// Um evento do Calendário do macOS, já fora do EventKit.
public struct CalendarEvent: Identifiable, Hashable, Sendable {
    /// Único mesmo entre ocorrências de um evento que se repete.
    public let id: String
    /// Para abrir o evento no app Calendário.
    public let eventIdentifier: String?
    public let title: String
    public let start: Date
    public let end: Date
    public let isAllDay: Bool
    public let location: String?
    public let calendarID: String
    public let calendarTitle: String
    public let color: EventColor
    /// Link de videochamada encontrado no evento (Zoom, Meet, Teams…).
    public let meetingURL: URL?

    public init(id: String, eventIdentifier: String? = nil, title: String, start: Date, end: Date,
                isAllDay: Bool = false, location: String? = nil, calendarID: String = "",
                calendarTitle: String = "", color: EventColor = EventColor(red: 0.6, green: 0.6, blue: 0.6),
                meetingURL: URL? = nil) {
        self.id = id
        self.eventIdentifier = eventIdentifier
        self.title = title
        self.start = start
        self.end = max(start, end)
        self.isAllDay = isAllDay
        self.location = location
        self.calendarID = calendarID
        self.calendarTitle = calendarTitle
        self.color = color
        self.meetingURL = meetingURL
    }

    public func isOngoing(at now: Date) -> Bool { start <= now && now < end }
    public func hasEnded(at now: Date) -> Bool { end <= now }
}

/// Regras da agenda: o que vem a seguir, os eventos de cada dia, rótulos de tempo e a grade do mês.
public enum CalendarAgenda {
    /// Eventos que ainda não acabaram: os de dia todo de hoje primeiro, depois os com horário
    /// (em andamento antes dos próximos), por início.
    public static func upcoming(_ events: [CalendarEvent], now: Date, calendar: Calendar = .current) -> [CalendarEvent] {
        events.filter { !$0.hasEnded(at: now) }
            .filter { !$0.isAllDay || calendar.isDate($0.start, inSameDayAs: now) || $0.isOngoing(at: now) }
            .sorted(by: order)
    }

    /// O próximo evento com horário: o que está acontecendo ou o primeiro a começar.
    public static func next(_ events: [CalendarEvent], now: Date) -> CalendarEvent? {
        events.filter { !$0.isAllDay && !$0.hasEnded(at: now) }.min { $0.start < $1.start }
    }

    /// Eventos que tocam o dia: os de dia todo primeiro, depois por início.
    public static func events(_ events: [CalendarEvent], on day: Date, calendar: Calendar = .current) -> [CalendarEvent] {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return events.filter { $0.start < end && ($0.end > start || ($0.start == $0.end && $0.start >= start)) }
            .sorted(by: order)
    }

    /// Dias (início de cada um) que têm algum evento dentro do intervalo.
    public static func busyDays(_ events: [CalendarEvent], from: Date, to: Date, calendar: Calendar = .current) -> Set<Date> {
        var days = Set<Date>()
        for event in events {
            var day = calendar.startOfDay(for: max(event.start, from))
            // Um evento que termina à meia-noite não ocupa o dia seguinte.
            let last = event.end > event.start ? event.end.addingTimeInterval(-1) : event.end
            while day <= min(last, to) {
                days.insert(day)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
        }
        return days
    }

    private static func order(_ a: CalendarEvent, _ b: CalendarEvent) -> Bool {
        if a.isAllDay != b.isAllDay { return a.isAllDay }
        if a.start != b.start { return a.start < b.start }
        return a.title.localizedStandardCompare(b.title) == .orderedAscending
    }

    // MARK: Rótulos

    /// Quando é: "Agora", "em 12 min", a hora de hoje, "Amanhã 09:00" ou o dia da semana.
    public static func relativeLabel(for event: CalendarEvent, now: Date, calendar: Calendar = .current,
                                     locale: Locale = L10n.current.locale) -> String {
        if event.isAllDay { return L10n.t("Dia todo", "All day") }
        if event.isOngoing(at: now) { return L10n.t("Agora", "Now") }
        let minutes = Int((event.start.timeIntervalSince(now) / 60).rounded(.up))
        if minutes <= 0 { return L10n.t("Agora", "Now") }
        if minutes < 60 { return L10n.t("em \(minutes) min", "in \(minutes) min") }
        let time = timeLabel(event.start, calendar: calendar, locale: locale)
        if calendar.isDate(event.start, inSameDayAs: now) { return time }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(event.start, inSameDayAs: tomorrow) {
            return L10n.t("Amanhã \(time)", "Tomorrow \(time)")
        }
        var weekday = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated)
        weekday.timeZone = calendar.timeZone
        return "\(event.start.formatted(weekday)) \(time)"
    }

    /// Hora curta no relógio do idioma (14:30 ou 2:30 PM).
    public static func timeLabel(_ date: Date, calendar: Calendar = .current, locale: Locale = L10n.current.locale) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar,
                                     timeZone: calendar.timeZone)
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// Duração curta: "45 min", "1 h", "1 h 30".
    public static func durationLabel(_ event: CalendarEvent) -> String {
        let minutes = max(0, Int((event.end.timeIntervalSince(event.start) / 60).rounded()))
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(String(format: "%02d", rest))"
    }

    // MARK: Caber sem rolar

    /// Como a lista de eventos ocupa uma área: linhas de duas linhas (`full`) ou de uma, quantas
    /// por coluna e quantos eventos aparecem. Sobrando eventos, a última coluna termina com a
    /// linha "+N mais" (só a altura dela).
    public struct Fit: Equatable, Sendable {
        public let full: Bool
        public let perColumn: Int
        public let shown: Int
        public let showsMore: Bool
    }

    public static func fit(count: Int, height: CGFloat, columns: Int = 1, fullRow: CGFloat = 32,
                           compactRow: CGFloat = 18, spacing: CGFloat = 4, moreRow: CGFloat = 14) -> Fit {
        let columns = max(1, columns)
        func plan(_ full: Bool) -> Fit {
            let row = full ? fullRow : compactRow
            let perColumn = WidgetSizeClass.fittingCount(available: height, rowHeight: row, spacing: spacing)
            guard count > perColumn * columns else { return Fit(full: full, perColumn: perColumn, shown: count, showsMore: false) }
            let last = WidgetSizeClass.fittingCount(available: height - moreRow - spacing, rowHeight: row, spacing: spacing)
            let shown = perColumn * (columns - 1) + last
            return Fit(full: full, perColumn: perColumn, shown: shown, showsMore: height >= moreRow)
        }
        // Duas linhas por evento (horário e local) quando mostram tudo ou ao menos três eventos;
        // senão, o que mostrar mais eventos.
        let full = plan(true)
        if full.shown == count || full.shown >= 3 { return full }
        let compact = plan(false)
        return compact.shown > full.shown ? compact : full
    }

    // MARK: Videochamadas

    /// Serviços de videochamada reconhecidos pelo endereço.
    static let meetingHosts = ["zoom.us", "zoom.com", "meet.google.com", "teams.microsoft.com", "teams.live.com",
                               "webex.com", "facetime.apple.com", "whereby.com", "meet.jit.si", "chime.aws",
                               "gotomeeting.com", "meet.goto.com", "around.co", "discord.gg", "app.slack.com"]

    /// O primeiro link de videochamada nos campos do evento (endereço, local, notas).
    public static func meetingURL(in texts: [String?]) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for case let text? in texts where !text.isEmpty {
            let range = NSRange(text.startIndex..., in: text)
            for match in detector.matches(in: text, range: range) {
                guard let url = match.url, isMeeting(url) else { continue }
                return url
            }
        }
        return nil
    }

    public static func isMeeting(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased() else { return false }
        return meetingHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    // MARK: Grade do mês

    /// Dias das semanas que cobrem o mês de `date`, a partir do primeiro dia da semana do
    /// calendário (4 a 6 semanas, sempre múltiplo de 7).
    public static func monthGrid(containing date: Date, calendar: Calendar = .current) -> [Date] {
        guard let month = calendar.dateInterval(of: .month, for: date) else { return [] }
        let first = calendar.startOfDay(for: month.start)
        let leading = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        guard let gridStart = calendar.date(byAdding: .day, value: -leading, to: first),
              let days = calendar.range(of: .day, in: .month, for: first)?.count else { return [] }
        let weeks = Int((Double(leading + days) / 7).rounded(.up))
        return (0..<(weeks * 7)).compactMap { calendar.date(byAdding: .day, value: $0, to: gridStart) }
    }

    /// Os sete dias da semana de `date`.
    public static func week(containing date: Date, calendar: Calendar = .current) -> [Date] {
        let day = calendar.startOfDay(for: date)
        let leading = (calendar.component(.weekday, from: day) - calendar.firstWeekday + 7) % 7
        guard let start = calendar.date(byAdding: .day, value: -leading, to: day) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    /// Iniciais dos dias da semana na ordem do calendário (D S T Q Q S S ou S M T W T F S).
    public static func weekdayInitials(calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        guard symbols.count == 7 else { return symbols }
        let offset = calendar.firstWeekday - 1
        return Array(symbols[offset...] + symbols[..<offset])
    }
}
