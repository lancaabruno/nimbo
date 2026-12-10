import AppKit
import EventKit
import NimboCore
import Observation

/// Eventos do app Calendário do macOS (iCloud, Google, Exchange e outras contas já adicionadas
/// ao Mac), pelo EventKit. Pede acesso só quando o usuário conecta. Nada consulta em intervalos:
/// o EventKit avisa quando algo muda, e a virada do dia também.
@MainActor @Observable
final class CalendarService {
    enum Access: Equatable {
        case notDetermined, granted, denied, restricted, writeOnly
    }

    struct CalendarInfo: Identifiable, Hashable {
        let id: String
        let title: String
        let source: String
        let color: EventColor
    }

    private(set) var access: Access
    /// Calendários de eventos, agrupáveis pela conta (`source`).
    private(set) var calendars: [CalendarInfo] = []
    private(set) var isRequesting = false
    private(set) var message: String?
    /// Sobe a cada mudança no Calendário; quem lê eventos passa a depender dela.
    private(set) var revision = 0

    /// Calendários escondidos nos Ajustes (pelo identificador do EventKit).
    var hiddenCalendarIDs: Set<String> {
        didSet {
            UserDefaults.standard.set(hiddenCalendarIDs.sorted(), forKey: "calendar.hiddenCalendars")
            invalidate()
        }
    }
    var showAllDay: Bool {
        didSet {
            UserDefaults.standard.set(showAllDay, forKey: "calendar.showAllDay")
            invalidate()
        }
    }
    var showDeclined: Bool {
        didSet {
            UserDefaults.standard.set(showDeclined, forKey: "calendar.showDeclined")
            invalidate()
        }
    }

    @ObservationIgnored private var store = EKEventStore()
    @ObservationIgnored private var cache: [String: [CalendarEvent]] = [:]
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        let defaults = UserDefaults.standard
        hiddenCalendarIDs = Set(defaults.stringArray(forKey: "calendar.hiddenCalendars") ?? [])
        showAllDay = defaults.object(forKey: "calendar.showAllDay") as? Bool ?? true
        showDeclined = defaults.object(forKey: "calendar.showDeclined") as? Bool ?? false
        access = Self.currentAccess()
        let center = NotificationCenter.default
        // Sem `object`: a loja é recriada depois que o acesso é dado.
        for name in [Notification.Name.EKEventStoreChanged, .NSCalendarDayChanged, .NSSystemTimeZoneDidChange,
                     .NSSystemClockDidChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.storeChanged() }
            })
        }
        if access == .granted { reloadCalendars() }
    }

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .writeOnly: .writeOnly
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
    }

    // MARK: Acesso

    /// Pede acesso na primeira vez; depois de negado, abre os Ajustes do Sistema.
    func connect() async {
        refreshAccess()
        switch access {
        case .notDetermined:
            isRequesting = true
            message = nil
            // O pedido do macOS aparece na frente só com o Nimbo ativo.
            NSApp.activate()
            do {
                _ = try await store.requestFullAccessToEvents()
            } catch {
                message = L10n.t("O macOS não abriu o pedido de acesso. Tente pelos Ajustes do Sistema.",
                                 "macOS didn't show the access request. Try from System Settings.")
            }
            isRequesting = false
            refreshAccess(force: true)
        case .denied, .writeOnly:
            openPrivacySettings()
        case .granted, .restricted:
            break
        }
    }

    /// Confere o acesso de novo (a pessoa pode ter mudado nos Ajustes do Sistema).
    func refreshAccess(force: Bool = false) {
        let current = Self.currentAccess()
        guard force || current != access else { return }
        access = current
        if current == .granted {
            // Uma loja criada antes do acesso não enxerga as contas: começa outra.
            store = EKEventStore()
            reloadCalendars()
        } else {
            calendars = []
            invalidate()
        }
    }

    func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: Eventos

    /// Eventos que tocam o intervalo, dos calendários visíveis. Guardados até o Calendário mudar.
    func events(from start: Date, to end: Date) -> [CalendarEvent] {
        _ = revision
        guard access == .granted, end > start else { return [] }
        let key = "\(start.timeIntervalSinceReferenceDate)|\(end.timeIntervalSinceReferenceDate)"
        if let cached = cache[key] { return cached }
        let visible = store.calendars(for: .event).filter { !hiddenCalendarIDs.contains($0.calendarIdentifier) }
        var result: [CalendarEvent] = []
        if !visible.isEmpty {
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: visible)
            result = store.events(matching: predicate).compactMap(convert)
        }
        if cache.count > 32 { cache.removeAll() }
        cache[key] = result
        return result
    }

    /// Do começo de hoje até daqui a uma semana: o que o Resumo e a agenda mostram a seguir.
    func upcoming(now: Date, calendar: Calendar = .current) -> [CalendarEvent] {
        let today = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 8, to: today) else { return [] }
        return CalendarAgenda.upcoming(events(from: today, to: end), now: now, calendar: calendar)
    }

    /// Eventos de um dia.
    func events(on day: Date, calendar: Calendar = .current) -> [CalendarEvent] {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return CalendarAgenda.events(events(from: start, to: end), on: start, calendar: calendar)
    }

    /// Dias com eventos entre as duas datas (para os pontinhos da grade do mês).
    func busyDays(from start: Date, to end: Date, calendar: Calendar = .current) -> Set<Date> {
        CalendarAgenda.busyDays(events(from: start, to: end), from: start, to: end, calendar: calendar)
    }

    var hasVisibleCalendars: Bool { calendars.contains { !hiddenCalendarIDs.contains($0.id) } }

    func setCalendar(_ id: String, visible: Bool) {
        if visible { hiddenCalendarIDs.remove(id) } else { hiddenCalendarIDs.insert(id) }
    }

    // MARK: Abrir

    /// Abre o evento no app Calendário; sem identificador, só o app.
    func open(_ event: CalendarEvent) {
        if let id = event.eventIdentifier,
           let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let url = URL(string: "ical://ekevent/\(encoded)?method=show&options=more"),
           NSWorkspace.shared.open(url) {
            return
        }
        openCalendarApp()
    }

    func openCalendarApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func join(_ event: CalendarEvent) {
        guard let url = event.meetingURL else { return }
        NSWorkspace.shared.open(url)
    }

    func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    // MARK: Interno

    private func storeChanged() {
        refreshAccess()
        if access == .granted { reloadCalendars() }
        invalidate()
    }

    private func invalidate() {
        cache.removeAll()
        revision &+= 1
    }

    private func reloadCalendars() {
        let list = store.calendars(for: .event).map { calendar in
            CalendarInfo(id: calendar.calendarIdentifier, title: calendar.title,
                         source: calendar.source?.title ?? "", color: Self.color(calendar.color))
        }
        .sorted { ($0.source, $0.title) < ($1.source, $1.title) }
        if list != calendars { calendars = list }
        invalidate()
    }

    private func convert(_ event: EKEvent) -> CalendarEvent? {
        if event.status == .canceled { return nil }
        if event.isAllDay && !showAllDay { return nil }
        if !showDeclined, event.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined { return nil }
        guard let start = event.startDate, let end = event.endDate else { return nil }
        let identifier = event.eventIdentifier ?? event.calendarItemIdentifier
        let title = event.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let location = event.location?.trimmingCharacters(in: .whitespacesAndNewlines)
        return CalendarEvent(
            id: "\(identifier)|\(start.timeIntervalSinceReferenceDate)",
            eventIdentifier: event.eventIdentifier,
            title: title.isEmpty ? L10n.t("Sem título", "Untitled") : title,
            start: start, end: end, isAllDay: event.isAllDay,
            location: location?.isEmpty == false ? location : nil,
            calendarID: event.calendar?.calendarIdentifier ?? "",
            calendarTitle: event.calendar?.title ?? "",
            color: Self.color(event.calendar?.color),
            meetingURL: CalendarAgenda.meetingURL(in: [event.url?.absoluteString, event.location, event.notes]))
    }

    private static func color(_ color: NSColor?) -> EventColor {
        guard let rgb = color?.usingColorSpace(.sRGB) else { return EventColor(red: 0.6, green: 0.6, blue: 0.6) }
        return EventColor(red: rgb.redComponent, green: rgb.greenComponent, blue: rgb.blueComponent)
    }
}
