import Foundation
import SwiftData
import Testing
@testable import OrielIntelligence
@testable import OrielModel

/// Use cases: what Oriel makes of things people give it, with a fake model reading
/// so the rules around the model (dates, titles, suggestions, failures) are tested.
@Suite("Use cases: understanding what you give")
@MainActor
struct UnderstandingUseCaseTests {
    let container: ModelContainer
    let context: ModelContext
    let today = ISO8601DateFormatter().date(from: "2026-12-04T10:00:00Z")!

    init() throws { container = try OrielStore.makeContainer(.inMemory); context = container.mainContext }

    private func understand(_ text: String, _ reading: ItemReading) async throws -> (GivenItem, Intention) {
        let item = try GiveService(context: context).give(.init(text: text))
        let service = UnderstandingService(context: context, reader: FakeReader(result: .success(reading)), now: { today })
        await service.processQueue()
        return (item, try #require(item.intention))
    }

    private func reading(_ kind: ReadingKind, _ title: String, date: String = "", time: String = "",
                         amount: String = "", length: String = "", unsure: [String] = [],
                         actions: [SuggestedAction.Kind] = []) -> ItemReading {
        ItemReading(kind: kind, title: title, date: date, time: time, amount: amount, length: length,
                    unsureFields: unsure, suggestedActions: actions.map { SuggestedAction(kind: $0, label: "\($0)") })
    }

    // MARK: Seen on device

    @Test("Exam where the model missed the date and put it in the title")
    func examDateInTitle() async throws {
        let (_, exam) = try await understand("Examen antropologia 14 diciembre",
            reading(.event, "Examen antropologia 14 diciembre", actions: [.addReminder, .makePlan, .addToCalendar]))
        #expect(exam.title == "Examen antropologia")
        let day = Calendar.current.dateComponents([.year, .month, .day], from: try #require(exam.dueDate))
        #expect(day.year == 2026 && day.month == 12 && day.day == 14)
        #expect(!exam.unsureFields.contains("date"))
        #expect(Set(exam.suggestions.map(\.kind)) == ["addToCalendar", "addReminder"])   // no plan for a bare event
    }

    @Test("A greeting gets no actions and no Check on the date")
    func greeting() async throws {
        let (_, note) = try await understand("Hola", reading(.note, "Hola", unsure: ["date"],
                                                             actions: [.addReminder, .makePlan, .addToCalendar]))
        #expect(note.suggestions.isEmpty)
        #expect(note.unsureFields.isEmpty)
        #expect(note.dueDate == nil)
    }

    // MARK: Everyday things

    @Test func billWithAmountAndDate() async throws {
        let (item, bill) = try await understand("Factura del agua: 38,50 €. Fecha límite de pago: 28/12/2026.",
            reading(.bill, "Factura del agua", date: "2026-12-28", amount: "38,50 €", actions: [.addReminder, .addToCalendar]))
        #expect(item.status == .understood)
        #expect(bill.kind == .bill)
        #expect(bill.fields["amount"] == "38,50 €")
        #expect(bill.suggestions.count == 2)
    }

    @Test func billWithoutDateCanOnlyBeAReminder() async throws {
        let (_, bill) = try await understand("Pagar la luz", reading(.bill, "Pagar la luz", actions: [.addToCalendar, .addReminder]))
        #expect(bill.suggestions.map(\.kind) == ["addReminder"])
    }

    @Test func assignmentKeepsLengthAndGetsAPlan() async throws {
        let (_, essay) = try await understand("Essay on social capital, 2,000 words, due 18 December",
            reading(.assignment, "Social capital essay", date: "2026-12-18", length: "2,000 words",
                    actions: [.addToCalendar, .makePlan]))
        #expect(essay.fields["length"] == "2,000 words")
        #expect(Set(essay.suggestions.map(\.kind)) == ["addToCalendar", "makePlan"])
    }

    @Test func assignmentWithoutDateDropsCalendar() async throws {
        let (_, essay) = try await understand("Essay on social capital",
            reading(.assignment, "Social capital essay", actions: [.addToCalendar, .makePlan, .addReminder]))
        #expect(!essay.suggestions.map(\.kind).contains("addToCalendar"))
    }

    @Test func ideaOnlyGetsAPlan() async throws {
        let (_, idea) = try await understand("idea: app para intercambiar plantas",
            reading(.idea, "App de plantas", actions: [.addToCalendar, .addReminder, .makePlan]))
        #expect(idea.suggestions.map(\.kind) == ["makePlan"])
    }

    @Test func duplicateSuggestionsAreMerged() async throws {
        let (_, event) = try await understand("Dentist 15 December 10:30",
            reading(.event, "Dentist", date: "2026-12-15", time: "10:30", actions: [.addToCalendar, .addToCalendar, .addReminder]))
        #expect(event.suggestions.map(\.kind) == ["addToCalendar", "addReminder"])
    }

    @Test func eventTimeIsKept() async throws {
        let (_, event) = try await understand("Cita médico 14 de diciembre a las 9:15",
            reading(.event, "Cita médico", date: "2026-12-14", time: "09:15"))
        let due = try #require(event.dueDate)
        #expect(Calendar.current.component(.hour, from: due) == 9)
        #expect(Calendar.current.component(.minute, from: due) == 15)
    }

    @Test func pastDateIsMarkedForChecking() async throws {
        let (_, event) = try await understand("Reunión 1 de diciembre", reading(.event, "Reunión", date: "2026-12-01"))
        #expect(event.unsureFields.contains("date"))
    }

    @Test func emptyTitleFallsBackToTheWords() async throws {
        let (_, note) = try await understand("Comprar pilas para el mando de la tele mañana o pasado",
                                             reading(.note, ""))
        #expect(note.title == "Comprar pilas para el mando de")
    }

    @Test func modelDateWinsOverTextDate() async throws {
        let (_, event) = try await understand("Moved from 9 Dec to 11 Dec",
            reading(.event, "Meeting", date: "2026-12-11"))
        #expect(Calendar.current.component(.day, from: try #require(event.dueDate)) == 11)
    }

    // MARK: Memory

    @Test func learnedPreferenceStartsSuggestionUnchecked() async throws {
        context.insert(Memory(statement: "You usually don't want reminders.", source: "test", key: "skip.addReminder"))
        let (_, essay) = try await understand("Essay due 18 December",
            reading(.assignment, "Essay", date: "2026-12-18", actions: [.addReminder, .addToCalendar]))
        let check7 = essay.suggestions.first { $0.kind == "addReminder" }?.selected == false
        #expect(check7)
        let check8 = essay.suggestions.first { $0.kind == "addToCalendar" }?.selected == true
        #expect(check8)
    }

    @Test func switchedOffPreferenceIsIgnored() async throws {
        let memory = Memory(statement: "You usually don't want reminders.", source: "test", key: "skip.addReminder")
        memory.enabled = false
        context.insert(memory)
        let (_, essay) = try await understand("Essay due 18 December",
            reading(.assignment, "Essay", date: "2026-12-18", actions: [.addReminder]))
        #expect(essay.suggestions.first?.selected == true)
    }

    // MARK: When reading fails, nothing is lost

    @Test("Failures keep the item", arguments: [
        (ReadingFailure.blocked, GivenStatus.note),
        (ReadingFailure.refused, GivenStatus.note),
        (ReadingFailure.unsupportedLanguage, GivenStatus.note),
        (ReadingFailure.unavailable, GivenStatus.queued),
        (ReadingFailure.tooLong, GivenStatus.failed)
    ])
    func failures(_ failure: ReadingFailure, _ expected: GivenStatus) async throws {
        let item = try GiveService(context: context).give(.init(text: "Something"))
        let service = UnderstandingService(context: context, reader: FakeReader(result: .failure(failure)), now: { today })
        await service.processQueue()
        #expect(item.status == expected)
        #expect(try context.fetchCount(FetchDescriptor<GivenItem>()) == 1)
    }

    @Test func queueStopsWhenTheModelGoesAway() async throws {
        let first = try GiveService(context: context).give(.init(text: "One"))
        let second = try GiveService(context: context).give(.init(text: "Two"))
        let service = UnderstandingService(context: context, reader: FakeReader(result: .failure(.unavailable)), now: { today })
        await service.processQueue()
        #expect(first.status == .queued && second.status == .queued)
    }

    @Test func liveReadingSavesTheResult() async throws {
        let item = try GiveService(context: context).give(.init(text: "Essay due 18 December"))
        let service = UnderstandingService(context: context,
            reader: FakeReader(result: .success(reading(.assignment, "Essay", date: "2026-12-18"))), now: { today })
        let intention = try await service.understand(item) { _ in }
        #expect(intention.title == "Essay")
        #expect(item.status == .understood)
    }
}
