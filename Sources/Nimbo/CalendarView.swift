import NimboCore
import SwiftUI

/// Calendário na língua do Nimbo, mas com o primeiro dia da semana escolhido no macOS.
@MainActor
func nimboCalendar() -> Calendar {
    var calendar = Calendar.current
    let firstWeekday = calendar.firstWeekday
    calendar.locale = L10n.current.locale
    calendar.firstWeekday = firstWeekday
    return calendar
}

extension EventColor {
    var color: Color { Color(red: red, green: green, blue: blue) }
}

/// Aba Calendário: o mês ao lado da agenda do dia escolhido; em larguras menores, a semana numa
/// faixa no alto. Tudo cabe na página: a agenda mostra os eventos que cabem e conta o resto.
struct CalendarView: View {
    var service: CalendarService
    var openSettings: () -> Void
    @Environment(\.notchPageSize) private var size
    @State private var selectedDay = Calendar.current.startOfDay(for: Date())
    @State private var shownMonth = Date()

    var body: some View {
        Group {
            if service.access == .granted {
                TimelineView(.everyMinute) { context in
                    content(now: context.date, calendar: nimboCalendar())
                }
            } else {
                CalendarAccessCard(service: service, size: size)
            }
        }
        .onAppear { service.refreshAccess() }
    }

    private var showsMonth: Bool { size.width >= 420 }
    private static let weekStripHeight: CGFloat = 42

    private func content(now: Date, calendar: Calendar) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if showsMonth {
                monthCard(now: now, calendar: calendar)
                    .frame(width: min(240, max(184, size.width * 0.42)), height: size.height)
            }
            VStack(spacing: 8) {
                if !showsMonth { weekStrip(now: now, calendar: calendar) }
                agenda(now: now, calendar: calendar,
                       height: size.height - (showsMonth ? 0 : Self.weekStripHeight + 8))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // MARK: Mês

    private func monthCard(now: Date, calendar: Calendar) -> some View {
        let days = CalendarAgenda.monthGrid(containing: shownMonth, calendar: calendar)
        let weeks = max(1, days.count / 7)
        let busy = busyDays(days, calendar: calendar)
        let padding: CGFloat = 10
        // Linhas do mês dividem a altura que sobra: com 6 semanas e o painel baixo, ficam menores.
        let cell = (size.height - padding * 2 - 20 - 12 - 8 - CGFloat(weeks - 1)) / CGFloat(weeks)
        let isCurrentMonth = calendar.isDate(shownMonth, equalTo: now, toGranularity: .month)
        return VStack(spacing: 4) {
            HStack(spacing: 2) {
                Text(monthTitle(calendar: calendar)).font(.system(size: 12, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 2)
                if !isCurrentMonth {
                    navButton("smallcircle.filled.circle", label: L10n.t("Ir para hoje", "Go to today")) {
                        shownMonth = now
                        selectedDay = calendar.startOfDay(for: now)
                    }
                }
                navButton("chevron.left", label: L10n.t("Mês anterior", "Previous month")) { shiftMonth(-1, calendar) }
                navButton("chevron.right", label: L10n.t("Próximo mês", "Next month")) { shiftMonth(1, calendar) }
            }
            .frame(height: 20)
            HStack(spacing: 0) {
                ForEach(Array(CalendarAgenda.weekdayInitials(calendar: calendar).enumerated()), id: \.offset) { _, initial in
                    Text(initial).font(.system(size: 9, weight: .medium)).foregroundStyle(Palette.muted)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 12)
            .accessibilityHidden(true)
            VStack(spacing: 1) {
                ForEach(0..<weeks, id: \.self) { week in
                    HStack(spacing: 0) {
                        ForEach(days[(week * 7)..<(week * 7 + 7)], id: \.self) { day in
                            dayCell(day, now: now, calendar: calendar, busy: busy.contains(day), height: cell)
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
        .padding(padding)
        .panelCard(cornerRadius: 14)
    }

    private func dayCell(_ day: Date, now: Date, calendar: Calendar, busy: Bool, height: CGFloat) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: selectedDay)
        let today = calendar.isDate(day, inSameDayAs: now)
        let inMonth = calendar.isDate(day, equalTo: shownMonth, toGranularity: .month)
        let showsDot = height >= 19
        return Button { selectedDay = calendar.startOfDay(for: day) } label: {
            ZStack {
                if selected {
                    Circle().fill(Palette.accent).frame(width: min(height, 24) - 1, height: min(height, 24) - 1)
                }
                Text("\(calendar.component(.day, from: day))")
                    .font(.system(size: min(11, max(8, height * 0.6)), weight: today || (busy && !showsDot) ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(selected ? .black : today ? Palette.accent : .white)
                    .opacity(inMonth || selected ? 1 : 0.35)
                if busy && showsDot && !selected {
                    Circle().fill(Palette.accent).frame(width: 3, height: 3)
                        .offset(y: min(height, 24) / 2 - 2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(calendar.locale ?? .current))
                            + (busy ? L10n.t(", com eventos", ", has events") : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func monthTitle(calendar: Calendar) -> String {
        let text = shownMonth.formatted(.dateTime.month(.wide).year().locale(calendar.locale ?? .current))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private func shiftMonth(_ offset: Int, _ calendar: Calendar) {
        guard let month = calendar.date(byAdding: .month, value: offset, to: shownMonth) else { return }
        shownMonth = month
        // Mantém o dia escolhido dentro do mês à vista.
        if !calendar.isDate(selectedDay, equalTo: month, toGranularity: .month),
           let first = calendar.dateInterval(of: .month, for: month)?.start {
            selectedDay = calendar.isDate(month, equalTo: Date(), toGranularity: .month) ? calendar.startOfDay(for: Date()) : first
        }
    }

    private func busyDays(_ days: [Date], calendar: Calendar) -> Set<Date> {
        guard let first = days.first, let last = days.last,
              let end = calendar.date(byAdding: .day, value: 1, to: last) else { return [] }
        return service.busyDays(from: first, to: end, calendar: calendar)
    }

    // MARK: Semana (larguras menores)

    private func weekStrip(now: Date, calendar: Calendar) -> some View {
        let days = CalendarAgenda.week(containing: selectedDay, calendar: calendar)
        let busy = busyDays(days, calendar: calendar)
        let initials = CalendarAgenda.weekdayInitials(calendar: calendar)
        return HStack(spacing: 0) {
            navButton("chevron.left", label: L10n.t("Semana anterior", "Previous week")) { shiftDay(-7, calendar) }
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                let selected = calendar.isDate(day, inSameDayAs: selectedDay)
                let today = calendar.isDate(day, inSameDayAs: now)
                Button { selectedDay = day } label: {
                    VStack(spacing: 2) {
                        Text(initials.indices.contains(index) ? initials[index] : "")
                            .font(.system(size: 8, weight: .medium)).foregroundStyle(Palette.muted)
                        Text("\(calendar.component(.day, from: day))")
                            .font(.system(size: 11, weight: today ? .bold : .regular)).monospacedDigit()
                            .foregroundStyle(selected ? .black : today ? Palette.accent : .white)
                            .frame(width: 20, height: 20)
                            .background(selected ? Palette.accent : .clear, in: Circle())
                        Circle().fill(busy.contains(day) ? Palette.accent : .clear).frame(width: 3, height: 3)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(calendar.locale ?? .current)))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            navButton("chevron.right", label: L10n.t("Próxima semana", "Next week")) { shiftDay(7, calendar) }
        }
        .padding(.horizontal, 4)
        .frame(height: Self.weekStripHeight)
        .panelCard(cornerRadius: 12)
    }

    private func shiftDay(_ offset: Int, _ calendar: Calendar) {
        if let day = calendar.date(byAdding: .day, value: offset, to: selectedDay) {
            selectedDay = day
            shownMonth = day
        }
    }

    // MARK: Agenda do dia

    private func agenda(now: Date, calendar: Calendar, height: CGFloat) -> some View {
        let events = service.events(on: selectedDay, calendar: calendar)
        let padding: CGFloat = 12
        let available = height - padding * 2 - 18 - 6
        let fit = CalendarAgenda.fit(count: events.count, height: available, fullRow: CalendarEventRow.fullHeight,
                                     compactRow: CalendarEventRow.compactHeight)
        let full = fit.full
        let shown = fit.shown
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(dayTitle(now: now, calendar: calendar)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if !events.isEmpty {
                    Text(L10n.t("\(events.count) \(events.count == 1 ? "evento" : "eventos")",
                                "\(events.count) \(events.count == 1 ? "event" : "events")"))
                        .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button { service.openCalendarApp() } label: {
                    Image(systemName: "arrow.up.forward.app").font(.system(size: 11)).foregroundStyle(Palette.muted)
                        .frame(width: 20, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L10n.t("Abrir o app Calendário", "Open the Calendar app"))
                .accessibilityLabel(L10n.t("Abrir o app Calendário", "Open the Calendar app"))
            }
            .frame(height: 18)
            if events.isEmpty {
                emptyDay(available: available)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(events.prefix(shown)) { event in
                        CalendarEventRow(event: event, now: now, calendar: calendar, full: full, service: service)
                    }
                    if fit.showsMore {
                        Button { service.openCalendarApp() } label: {
                            Text(L10n.t("+\(events.count - shown) mais no Calendário", "+\(events.count - shown) more in Calendar"))
                                .font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.accent)
                                .frame(height: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(padding)
        .frame(maxWidth: .infinity)
        .frame(height: max(0, height), alignment: .topLeading)
        .panelCard(cornerRadius: 14)
    }

    @ViewBuilder private func emptyDay(available: CGFloat) -> some View {
        let title: String = !service.hasVisibleCalendars
            ? (service.calendars.isEmpty ? L10n.t("Nenhum calendário neste Mac", "No calendars on this Mac")
                                         : L10n.t("Todos os calendários estão ocultos", "All calendars are hidden"))
            : L10n.t("Nada marcado", "Nothing scheduled")
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "calendar").font(.system(size: 18, weight: .light)).foregroundStyle(Palette.accent)
                Text(title).font(.system(size: 12, weight: .medium))
                emptyDetail
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 12, weight: .medium))
                emptyDetail
            }
            Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var emptyDetail: some View {
        if !service.hasVisibleCalendars {
            Button(service.calendars.isEmpty ? L10n.t("Abrir o app Calendário", "Open the Calendar app")
                                             : L10n.t("Escolher calendários", "Choose calendars")) {
                if service.calendars.isEmpty { service.openCalendarApp() } else { openSettings() }
            }
            .buttonStyle(.plain).font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.accent)
        } else {
            Text(L10n.t("Um dia livre na agenda.", "A free day on the calendar."))
                .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
        }
    }

    private func dayTitle(now: Date, calendar: Calendar) -> String {
        if calendar.isDate(selectedDay, inSameDayAs: now) { return L10n.t("Hoje", "Today") }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(selectedDay, inSameDayAs: tomorrow) {
            return L10n.t("Amanhã", "Tomorrow")
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(selectedDay, inSameDayAs: yesterday) {
            return L10n.t("Ontem", "Yesterday")
        }
        let text = selectedDay.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(calendar.locale ?? .current))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private func navButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.muted)
                .frame(width: 18, height: 18).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Um evento na agenda: cor do calendário, título, horário e local. Clique abre no Calendário;
/// com link de videochamada, o botão Entrar abre a chamada.
struct CalendarEventRow: View {
    let event: CalendarEvent
    let now: Date
    let calendar: Calendar
    /// Duas linhas (título e horário) ou uma só, quando falta altura.
    let full: Bool
    var service: CalendarService
    /// No Resumo o widget inteiro abre a aba: a linha só mostra (o botão Entrar continua).
    var interactive = true
    /// Lista que atravessa dias (Resumo): o horário diz o dia quando não é hoje.
    var showsDay = false

    static let fullHeight: CGFloat = 32
    static let compactHeight: CGFloat = 18

    private var ended: Bool { event.hasEnded(at: now) }
    private var locale: Locale { calendar.locale ?? .current }
    /// Outro dia, numa lista de vários dias: "Amanhã 09:00", "qua 14:00".
    private var isOtherDay: Bool {
        showsDay && !event.isOngoing(at: now) && !calendar.isDate(event.start, inSameDayAs: now)
    }
    private var startLabel: String {
        if event.isAllDay { return L10n.t("Dia todo", "All day") }
        return isOtherDay ? CalendarAgenda.relativeLabel(for: event, now: now, calendar: calendar, locale: locale)
                          : CalendarAgenda.timeLabel(event.start, calendar: calendar, locale: locale)
    }
    private var timeRange: String {
        if event.isAllDay { return L10n.t("Dia todo", "All day") }
        if isOtherDay { return startLabel }
        let start = CalendarAgenda.timeLabel(event.start, calendar: calendar, locale: calendar.locale ?? .current)
        let end = CalendarAgenda.timeLabel(event.end, calendar: calendar, locale: calendar.locale ?? .current)
        return "\(start) – \(end)"
    }
    /// Em andamento ou começando em menos de uma hora.
    private var isSoon: Bool {
        !event.isAllDay && !ended && event.start.timeIntervalSince(now) < 3600
    }

    var body: some View {
        HStack(spacing: 8) {
            if full {
                RoundedRectangle(cornerRadius: 1.5).fill(event.color.color).frame(width: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    HStack(spacing: 4) {
                        Text(timeRange).monospacedDigit()
                        if let location = event.location, event.meetingURL == nil || !location.hasPrefix("http") {
                            Text("· \(location)")
                        }
                    }
                    .font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(1)
                }
            } else {
                Circle().fill(event.color.color).frame(width: 6, height: 6)
                Text(startLabel)
                    .font(.system(size: 10)).monospacedDigit().foregroundStyle(Palette.muted).lineLimit(1)
                    .fixedSize()
                Text(event.title).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
            Spacer(minLength: 4)
            trailing
        }
        .frame(height: full ? Self.fullHeight : Self.compactHeight)
        .opacity(ended ? 0.45 : 1)
        .modifier(OpensEvent(enabled: interactive) { service.open(event) })
    }

    @ViewBuilder private var trailing: some View {
        if event.meetingURL != nil, !ended {
            Button { service.join(event) } label: {
                Group {
                    if full { Label(L10n.t("Entrar", "Join"), systemImage: "video.fill").labelStyle(.titleAndIcon) }
                    else { Image(systemName: "video.fill") }
                }
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(.black)
                .padding(.horizontal, full ? 8 : 5).frame(height: full ? 20 : 16)
                .background(Palette.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .help(L10n.t("Entrar na chamada", "Join the call"))
            .accessibilityLabel(L10n.t("Entrar na chamada de \(event.title)", "Join the call for \(event.title)"))
        } else if isSoon {
            Text(CalendarAgenda.relativeLabel(for: event, now: now, calendar: calendar, locale: calendar.locale ?? .current))
                .font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(Palette.accent)
                .lineLimit(1).fixedSize()
        }
    }
}

/// Clique abre o evento no Calendário (só na aba; no Resumo o widget abre a aba).
private struct OpensEvent: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if enabled {
            content
                .contentShape(Rectangle())
                .onTapGesture(perform: action)
                .help(L10n.t("Abrir no Calendário", "Open in Calendar"))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { action() }
        } else {
            content.accessibilityElement(children: .combine)
        }
    }
}

/// Sem acesso ao calendário: explica e oferece o próximo passo (conectar ou abrir os Ajustes).
struct CalendarAccessCard: View {
    var service: CalendarService
    var size: CGSize

    private var title: String {
        switch service.access {
        case .notDetermined, .granted: L10n.t("Conecte seu calendário", "Connect your calendar")
        case .denied: L10n.t("Acesso ao calendário negado", "Calendar access denied")
        case .writeOnly: L10n.t("O Nimbo precisa ler a agenda", "Nimbo needs to read your calendar")
        case .restricted: L10n.t("Calendário bloqueado", "Calendar blocked")
        }
    }

    private var detail: String {
        switch service.access {
        case .notDetermined, .granted:
            L10n.t("Veja os próximos eventos aqui e no Resumo. O Nimbo lê o app Calendário (iCloud, Google, Exchange) e nada sai do Mac.",
                   "See what's next here and in the Overview. Nimbo reads the Calendar app (iCloud, Google, Exchange) and nothing leaves your Mac.")
        case .denied:
            L10n.t("Libere o Nimbo em Ajustes do Sistema → Privacidade e Segurança → Calendários.",
                   "Allow Nimbo in System Settings → Privacy & Security → Calendars.")
        case .writeOnly:
            L10n.t("O acesso atual só deixa adicionar eventos. Escolha Acesso Total em Ajustes do Sistema → Calendários.",
                   "The current access only allows adding events. Choose Full Access in System Settings → Calendars.")
        case .restricted:
            L10n.t("Um perfil de gestão deste Mac não permite o acesso ao calendário.",
                   "A management profile on this Mac doesn't allow calendar access.")
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            if size.width >= 300 {
                Image(systemName: "calendar.badge.plus").font(.system(size: 30, weight: .light))
                    .foregroundStyle(Palette.accent).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 15, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                ViewThatFits(in: .vertical) {
                    Text(detail).font(.system(size: 11)).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail).font(.system(size: 10)).foregroundStyle(Palette.muted).lineLimit(2)
                    EmptyView()
                }
                CalendarConnectButton(service: service)
                if let message = service.message {
                    Text(message).font(.system(size: 10)).foregroundStyle(.orange).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panelCard(cornerRadius: 14)
    }
}

/// Conectar (primeira vez) ou abrir os Ajustes do Sistema (negado). Nada quando bloqueado.
struct CalendarConnectButton: View {
    var service: CalendarService
    var small = false

    var body: some View {
        if service.access != .restricted && service.access != .granted {
            Button { Task { await service.connect() } } label: {
                HStack(spacing: 6) {
                    if service.isRequesting { ProgressView().controlSize(.mini) }
                    Text(service.access == .notDetermined
                         ? (small ? L10n.t("Conectar", "Connect") : L10n.t("Conectar calendário", "Connect Calendar"))
                         : (small ? L10n.t("Ajustes", "Settings") : L10n.t("Abrir Ajustes do Sistema", "Open System Settings")))
                        .lineLimit(1)
                }
                .font(.system(size: small ? 10 : 12, weight: .medium)).foregroundStyle(.black)
                .padding(.horizontal, small ? 10 : 14).frame(height: small ? 22 : 28)
                .background(Palette.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(service.isRequesting)
        }
    }
}
