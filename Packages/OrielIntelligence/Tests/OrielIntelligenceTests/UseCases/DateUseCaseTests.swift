import Foundation
import Testing
@testable import OrielIntelligence

/// Use cases: finding dates and times written in what people give Oriel, in English and Spanish.
/// "Today" is Friday 4 December 2026 throughout.
@Suite("Use cases: dates in what you give")
struct DateUseCaseTests {
    static let today = ISO8601DateFormatter().date(from: "2026-12-04T10:00:00Z")!

    struct Case: CustomTestStringConvertible, Sendable {
        let text: String
        let date: String
        var time: String = ""
        var testDescription: String { text }
    }

    @Test("Finds the date", arguments: [
        // Spanish
        Case(text: "Examen antropologia 14 diciembre", date: "2026-12-14"),
        Case(text: "Entrega el 16 de diciembre de 2026", date: "2026-12-16"),
        Case(text: "Cita en el médico el lunes 14 de diciembre a las 9:15", date: "2026-12-14", time: "09:15"),
        Case(text: "Parcial de estadística 20 enero", date: "2027-01-20"),
        Case(text: "Renovar el DNI antes del 31 de enero de 2027", date: "2027-01-31"),
        Case(text: "Factura del agua, pagar antes del 28/12/2026", date: "2026-12-28"),
        Case(text: "Reunión 9/12 a las 17:30", date: "2026-12-09", time: "17:30"),
        Case(text: "Cumple de Ana 2 de diciembre", date: "2027-12-02"),        // already past: next year
        Case(text: "Llamar al casero mañana", date: "2026-12-05"),
        Case(text: "Comprar regalo hoy", date: "2026-12-04"),
        Case(text: "Final de historia 3 de febrero", date: "2027-02-03"),
        Case(text: "Entrega TFG 15 sept", date: "2027-09-15"),
        // English
        Case(text: "Design review moved to Wed 9 Dec, 15:00", date: "2026-12-09", time: "15:00"),
        Case(text: "Essay due December 18", date: "2026-12-18"),
        Case(text: "Lab report due Dec 10th", date: "2026-12-10"),
        Case(text: "Tax return deadline 20 January 2027", date: "2027-01-20"),
        Case(text: "Dentist 15th December at 10:30", date: "2026-12-15", time: "10:30"),
        Case(text: "Call the landlord tomorrow", date: "2026-12-05"),
        Case(text: "Pay rent today", date: "2026-12-04"),
        Case(text: "Release on 2027-03-01", date: "2027-03-01"),
        Case(text: "Permission slip by 7/12", date: "2026-12-07")
    ])
    func findsTheDate(_ c: Case) throws {
        let match = try #require(TextDateFinder.find(in: c.text, today: Self.today))
        #expect(match.date == c.date)
        #expect(match.time == c.time)
    }

    @Test("Doesn't invent a date", arguments: [
        "Hola",
        "idea: a podcast about old maps of Madrid",
        "Trabajo de 3.000 palabras",
        "Read the article someone sent me",
        "Comprar 2 kg de manzanas",
        "Estudiar por la mañana",               // "mañana" here means morning, not tomorrow
        "Version 2.5 of the app",
        "Room 4B"
    ])
    func noDate(_ text: String) {
        #expect(TextDateFinder.find(in: text, today: Self.today) == nil)
    }

    @Test("Impossible dates are dropped", arguments: ["31 febrero", "2026-02-30", "32/12", "14/13"])
    func impossible(_ text: String) {
        #expect(TextDateFinder.find(in: text, today: Self.today) == nil)
    }

    @Test("Takes the date out of the title", arguments: [
        ("Examen antropologia 14 diciembre", "14 diciembre", "Examen antropologia"),
        ("Essay due December 18", "december 18", "Essay"),
        ("Cita médico el 14 de diciembre", "14 de diciembre", "Cita médico"),
        ("14 diciembre", "14 diciembre", "14 diciembre")     // nothing left: keep the original
    ])
    func strip(_ title: String, _ phrase: String, _ expected: String) {
        #expect(TextDateFinder.strip(phrase, from: title) == expected)
    }

    // MARK: Dates from the model

    @Test func modelDateWithoutTimeMeansEndOfDay() throws {
        let result = DateResolver.resolve(date: "2026-12-18", time: "", today: Self.today)
        let date = try #require(result.date)
        #expect(Calendar.current.component(.hour, from: date) == 23)
        #expect(Calendar.current.component(.minute, from: date) == 59)
        #expect(!result.isPast)
    }

    @Test func todayWithoutTimeIsNotPast() {
        #expect(!DateResolver.resolve(date: "2026-12-04", time: "", today: Self.today).isPast)
    }

    @Test func yesterdayIsPast() {
        #expect(DateResolver.resolve(date: "2026-12-03", time: "", today: Self.today).isPast)
    }

    @Test("Model output that isn't a date is ignored", arguments: [
        ("next week", ""), ("2026-13-01", ""), ("2026-02-31", ""), ("", "10:00"), ("2026/12/18", "")
    ])
    func badModelDates(_ date: String, _ time: String) {
        #expect(DateResolver.resolve(date: date, time: time, today: Self.today).date == nil)
    }

    @Test func badTimeFallsBackToEndOfDay() throws {
        let date = try #require(DateResolver.resolve(date: "2026-12-18", time: "25:99", today: Self.today).date)
        #expect(Calendar.current.component(.hour, from: date) == 23)
    }
}
