import Foundation
import SwiftData
import Testing
@testable import OrielIntelligence
@testable import OrielModel

@MainActor
struct MemoryTests {
    let container: ModelContainer
    let context: ModelContext

    init() throws {
        container = try OrielStore.makeContainer(.inMemory); context = container.mainContext
    }

    /// An intention that reached Confirm, with the reminder suggestion kept or dropped.
    private func reviewed(keptReminder: Bool) {
        let i = Intention(kind: .assignment, title: "Essay")
        context.insert(i)
        i.suggestions = [
            SuggestedActionRecord(kind: "addToCalendar", label: "Calendar", selected: true),
            SuggestedActionRecord(kind: "addReminder", label: "Reminder", selected: keptReminder)
        ]
        let record = ActionRecord(kind: .calendarEvent, externalIdentifier: "e")
        context.insert(record)
        record.intention = i
    }

    @Test func droppingASuggestionUsuallyCreatesAMemory() {
        for _ in 0..<3 { reviewed(keptReminder: false) }
        let service = MemoryService(context: context)
        service.learnFromChoices()
        #expect(service.prefersWithout("addReminder"))
        #expect(!service.prefersWithout("addToCalendar"))
    }

    @Test func twoDropsAreNotEnough() {
        for _ in 0..<2 { reviewed(keptReminder: false) }
        let service = MemoryService(context: context)
        service.learnFromChoices()
        #expect(!service.prefersWithout("addReminder"))
    }

    @Test func aSwitchedOffMemoryStaysOff() throws {
        for _ in 0..<3 { reviewed(keptReminder: false) }
        let service = MemoryService(context: context)
        service.learnFromChoices()
        let memory = try #require(try context.fetch(FetchDescriptor<Memory>()).first)
        memory.enabled = false
        reviewed(keptReminder: false)
        service.learnFromChoices()
        #expect(!service.prefersWithout("addReminder"))
        #expect(try context.fetchCount(FetchDescriptor<Memory>()) == 1)
    }

    @Test func toldMemoriesGoToThePlannerOnly() {
        let service = MemoryService(context: context)
        service.remember("I work best after lunch")
        #expect(service.toldNotes() == ["I work best after lunch"])
    }
}
