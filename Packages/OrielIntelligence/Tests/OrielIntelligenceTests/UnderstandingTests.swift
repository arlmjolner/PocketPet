import Foundation
import SwiftData
import Testing
@testable import OrielIntelligence
@testable import OrielModel

/// Canned readings so logic is tested without the real model.
struct FakeReader: ReadingSource {
    var result: Result<ItemReading, ReadingFailure>

    func read(_ input: ReadingInput, today: Date) -> AsyncThrowingStream<ReadingEvent, Error> {
        AsyncThrowingStream { continuation in
            switch result {
            case .success(let reading): continuation.yield(.complete(reading)); continuation.finish()
            case .failure(let error): continuation.finish(throwing: error)
            }
        }
    }

    func readFully(_ input: ReadingInput, today: Date) async throws -> ItemReading {
        try result.get()
    }
}

private let today = ISO8601DateFormatter().date(from: "2026-12-04T10:00:00Z")!

private func essayReading(date: String = "2026-12-18") -> ItemReading {
    ItemReading(kind: .assignment, title: "Social capital essay", date: date, time: "",
                amount: "", length: "2,000 words", unsureFields: [],
                suggestedActions: [
                    SuggestedAction(kind: .addToCalendar, label: "Add the deadline to Calendar"),
                    SuggestedAction(kind: .makePlan, label: "Make a five-step writing plan")
                ])
}

@MainActor
struct UnderstandingServiceTests {
    let container: ModelContainer
    let context: ModelContext

    init() throws {
        container = try OrielStore.makeContainer(.inMemory); context = container.mainContext
    }

    private func queuedItem(_ text: String) throws -> GivenItem {
        try GiveService(context: context).give(.init(text: text))
    }

    @Test func aReadingBecomesAnIntention() async throws {
        let item = try queuedItem("Essay on social capital, 2,000 words, due the 18th")
        let service = UnderstandingService(context: context, reader: FakeReader(result: .success(essayReading())), now: { today })
        await service.processQueue()

        let intention = try #require(item.intention)
        #expect(item.status == .understood)
        #expect(intention.kind == .assignment)
        #expect(intention.title == "Social capital essay")
        #expect(intention.fields["length"] == "2,000 words")
        #expect(intention.suggestions.count == 2)
        #expect(intention.dueDate != nil)
        #expect(intention.unsureFields.isEmpty)
    }

    @Test func aPastDateIsMarkedForChecking() async throws {
        let item = try queuedItem("Essay due 1 December")
        let service = UnderstandingService(context: context, reader: FakeReader(result: .success(essayReading(date: "2026-12-01"))), now: { today })
        await service.processQueue()
        #expect(item.intention?.unsureFields.contains("date") == true)
    }

    @Test func blockedContentIsKeptAsANote() async throws {
        let item = try queuedItem("Something the guardrails block")
        let service = UnderstandingService(context: context, reader: FakeReader(result: .failure(.blocked)), now: { today })
        await service.processQueue()
        #expect(item.status == .note)
        #expect(item.intention?.kind == .note)
    }

    @Test func unavailableModelLeavesItemsQueued() async throws {
        let item = try queuedItem("Pay the electricity bill, 64 euros, by Friday")
        let service = UnderstandingService(context: context, reader: FakeReader(result: .failure(.unavailable)), now: { today })
        await service.processQueue()
        #expect(item.status == .queued)
        #expect(item.intention == nil)
    }
}

struct DateResolverTests {
    @Test func dateOnlyMeansEndOfDay() throws {
        let result = DateResolver.resolve(date: "2026-12-18", time: "", today: today)
        let date = try #require(result.date)
        #expect(Calendar.current.component(.hour, from: date) == 23)
        #expect(!result.isPast)
    }

    @Test func impossibleDatesAreDropped() {
        #expect(DateResolver.resolve(date: "2026-02-31", time: "", today: today).date == nil)
        #expect(DateResolver.resolve(date: "next week", time: "", today: today).date == nil)
    }

    @Test func timeIsApplied() throws {
        let date = try #require(DateResolver.resolve(date: "2026-12-18", time: "09:30", today: today).date)
        #expect(Calendar.current.component(.minute, from: date) == 30)
    }
}

struct TextDateFinderTests {
    let today = ISO8601DateFormatter().date(from: "2026-12-04T10:00:00Z")!

    @Test func spanishDayAndMonthWithoutYear() throws {
        let match = try #require(TextDateFinder.find(in: "Examen antropologia 14 diciembre", today: today))
        #expect(match.date == "2026-12-14")
        #expect(TextDateFinder.strip(match.phrase, from: "Examen antropologia 14 diciembre") == "Examen antropologia")
    }

    @Test func pastDayMeansNextYear() throws {
        #expect(TextDateFinder.find(in: "Cumple de Ana 2 de diciembre", today: today)?.date == "2027-12-02")
    }

    @Test func englishAndTime() throws {
        let match = try #require(TextDateFinder.find(in: "Design review moved to Wed 9 Dec, 15:00", today: today))
        #expect(match.date == "2026-12-09")
        #expect(match.time == "15:00")
    }

    @Test func wordCountsAreNotDates() {
        #expect(TextDateFinder.find(in: "3.000 palabras sobre la Transición", today: today) == nil)
        #expect(TextDateFinder.find(in: "Hola", today: today) == nil)
    }
}

struct SuggestionRuleTests {
    @Test func notesWithoutADateGetNoActions() {
        #expect(UnderstandingService.allowedActions(kind: .note, hasDate: false).isEmpty)
    }

    @Test func calendarNeedsADate() {
        #expect(!UnderstandingService.allowedActions(kind: .assignment, hasDate: false).contains("addToCalendar"))
        #expect(UnderstandingService.allowedActions(kind: .event, hasDate: true).contains("addToCalendar"))
    }
}
