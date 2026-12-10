import Foundation
import Testing
@testable import NimboCore

@Suite("Agenda do calendário", .serialized)
struct CalendarAgendaTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        calendar.firstWeekday = 1
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, month: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func event(_ id: String, _ start: Date, _ end: Date, allDay: Bool = false) -> CalendarEvent {
        CalendarEvent(id: id, title: id, start: start, end: end, isAllDay: allDay)
    }

    @Test("A seguir: dia todo de hoje primeiro, depois em andamento e próximos; os que acabaram saem")
    func upcoming() {
        let now = date(10, 10)
        let events = [
            event("later", date(10, 15), date(10, 16)),
            event("done", date(10, 8), date(10, 9)),
            event("now", date(10, 9, 30), date(10, 10, 30)),
            event("allday", date(10), date(11), allDay: true),
            event("tomorrowAllDay", date(11), date(12), allDay: true),
            event("tomorrow", date(11, 9), date(11, 10)),
        ]
        #expect(CalendarAgenda.upcoming(events, now: now, calendar: calendar).map(\.id) == ["allday", "now", "later", "tomorrow"])
        #expect(CalendarAgenda.next(events, now: now)?.id == "now")
    }

    @Test("Eventos de um dia incluem os que atravessam a meia-noite")
    func eventsOnDay() {
        let events = [
            event("overnight", date(9, 22), date(10, 2)),
            event("morning", date(10, 9), date(10, 10)),
            event("endsAtMidnight", date(9, 20), date(10, 0)),
            event("allday", date(10), date(11), allDay: true),
            event("other", date(11, 9), date(11, 10)),
        ]
        #expect(CalendarAgenda.events(events, on: date(10, 12), calendar: calendar).map(\.id) == ["allday", "overnight", "morning"])
    }

    @Test("Dias ocupados no intervalo, sem contar o dia seguinte de quem termina à meia-noite")
    func busyDays() {
        let events = [
            event("trip", date(10), date(13), allDay: true),
            event("late", date(14, 20), date(15, 0)),
        ]
        let days = CalendarAgenda.busyDays(events, from: date(1), to: date(31), calendar: calendar)
        #expect(days == [date(10), date(11), date(12), date(14)])
    }

    /// Lê o idioma padrão (português) sem trocá-lo: L10n é global e outras suítes rodam em paralelo.
    @Test("Rótulos de quando: agora, minutos, amanhã e dia todo")
    func relativeLabels() {
        let locale = Locale(identifier: "pt_BR")
        let now = date(10, 10)
        func label(_ e: CalendarEvent) -> String {
            CalendarAgenda.relativeLabel(for: e, now: now, calendar: calendar, locale: locale)
        }
        #expect(label(event("a", date(10, 9), date(10, 11))) == "Agora")
        #expect(label(event("b", date(10, 10, 12), date(10, 11))) == "em 12 min")
        #expect(label(event("c", date(10, 14, 30), date(10, 15))) == "14:30")
        // A hora segue o formato curto do idioma (9:00 ou 09:00, conforme a versão do ICU).
        let tomorrow = label(event("d", date(11, 9), date(11, 10)))
        #expect(tomorrow.hasPrefix("Amanhã ") && tomorrow.hasSuffix("9:00"))
        #expect(label(event("e", date(10), date(11), allDay: true)) == "Dia todo")
        #expect(CalendarAgenda.timeLabel(date(10, 14, 30), calendar: calendar, locale: Locale(identifier: "en_US"))
                .hasPrefix("2:30"))
    }

    @Test("Lista cabe sem rolar: duas linhas por evento só quando mostram o bastante")
    func fit() {
        // Cabem todos em duas linhas.
        #expect(CalendarAgenda.fit(count: 2, height: 80) == .init(full: true, perColumn: 2, shown: 2, showsMore: false))
        // Duas linhas mostrariam só um evento e o "+N": uma linha só mostra dois.
        #expect(CalendarAgenda.fit(count: 6, height: 71) == .init(full: false, perColumn: 3, shown: 2, showsMore: true))
        // Altura de sobra: duas linhas, três eventos e o "+N" no lugar do quarto.
        #expect(CalendarAgenda.fit(count: 6, height: 137) == .init(full: true, perColumn: 3, shown: 3, showsMore: true))
        // Em colunas, só a última termina com o "+N".
        #expect(CalendarAgenda.fit(count: 9, height: 40, columns: 3) == .init(full: false, perColumn: 2, shown: 5, showsMore: true))
        // Um evento só e pouca altura.
        #expect(CalendarAgenda.fit(count: 1, height: 20) == .init(full: false, perColumn: 1, shown: 1, showsMore: false))
        #expect(CalendarAgenda.fit(count: 3, height: 10).shown == 0)
    }

    @Test("Duração curta")
    func duration() {
        #expect(CalendarAgenda.durationLabel(event("a", date(10, 9), date(10, 9, 45))) == "45 min")
        #expect(CalendarAgenda.durationLabel(event("b", date(10, 9), date(10, 10))) == "1 h")
        #expect(CalendarAgenda.durationLabel(event("c", date(10, 9), date(10, 10, 30))) == "1 h 30")
    }

    @Test("Link de videochamada nas notas ou no local; outros links não contam")
    func meetingLinks() {
        let notes = "Agenda: https://docs.example.com/x\nJoin: https://us02web.zoom.us/j/123456?pwd=abc"
        #expect(CalendarAgenda.meetingURL(in: [nil, "Sala 3", notes])?.host == "us02web.zoom.us")
        #expect(CalendarAgenda.meetingURL(in: ["https://meet.google.com/abc-defg-hij"])?.absoluteString == "https://meet.google.com/abc-defg-hij")
        #expect(CalendarAgenda.meetingURL(in: ["https://example.com/zoom.us", "sem link"]) == nil)
        #expect(CalendarAgenda.isMeeting(URL(string: "https://teams.microsoft.com/l/meetup-join/xyz")!))
        #expect(!CalendarAgenda.isMeeting(URL(string: "ftp://zoom.us/j/1")!))
    }

    @Test("Grade do mês em semanas inteiras, a partir do primeiro dia da semana")
    func monthGrid() {
        // Fevereiro de 2026 começa num domingo e tem 28 dias: quatro semanas exatas.
        let february = CalendarAgenda.monthGrid(containing: date(14, month: 2), calendar: calendar)
        #expect(february.count == 28)
        #expect(february.first == date(1, month: 2))
        // Dezembro de 2026 começa numa terça: a grade começa no domingo, 29 de novembro.
        let december = CalendarAgenda.monthGrid(containing: date(10), calendar: calendar)
        #expect(december.count == 35)
        #expect(december.first == date(29, month: 11))
        #expect(december.last == calendar.date(from: DateComponents(year: 2027, month: 1, day: 2)))
        var monday = calendar
        monday.firstWeekday = 2
        #expect(CalendarAgenda.monthGrid(containing: date(10), calendar: monday).first == date(30, month: 11))
        #expect(CalendarAgenda.week(containing: date(10, 15), calendar: monday).first == date(7))
    }

    @Test("Iniciais da semana seguem o primeiro dia do calendário")
    func weekdayInitials() {
        var monday = calendar
        monday.locale = Locale(identifier: "en_US")
        monday.firstWeekday = 2
        #expect(CalendarAgenda.weekdayInitials(calendar: monday) == ["M", "T", "W", "T", "F", "S", "S"])
    }
}
