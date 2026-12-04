import Foundation
import SwiftData
import Testing
@testable import OrielActions
@testable import OrielIntelligence
@testable import OrielModel

/// Records calls instead of touching Calendar and Reminders.
final class FakeWriter: CalendarWriter, @unchecked Sendable {
    var allow = true
    var events: [String: String] = [:]      // id → title
    var reminders: [String: String] = [:]
    var removed: [String] = []

    func requestAccess(for kind: ActionKind) async throws -> Bool { allow }
    func addEvent(title: String, start: Date, allDay: Bool, notes: String?, minutes: Int) async throws -> String {
        let id = "e\(events.count)"; events[id] = title; return id
    }
    func addReminder(title: String, due: Date?, notes: String?) async throws -> String {
        let id = "r\(reminders.count)"; reminders[id] = title; return id
    }
    func remove(_ kind: ActionKind, identifier: String) async throws { removed.append(identifier) }
}

/// Fails, so PlanService falls back to the template plan.
struct FailingPlanner: Planner {
    func plan(_ request: PlanRequest) async throws -> [PlannedStep] {
        throw ReadingFailure.unavailable
    }
}

@MainActor
struct ActionServiceTests {
    let container: ModelContainer
    let context: ModelContext
    let writer = FakeWriter()

    init() throws {
        container = try OrielStore.makeContainer(.inMemory); context = container.mainContext
    }

    private func essay(withDate: Bool = true, suggestions: [String] = ["addToCalendar", "addReminder", "makePlan"]) -> Intention {
        let due = withDate ? Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: .now.addingTimeInterval(14 * 86_400)) : nil
        let intention = Intention(kind: .assignment, title: "Social capital essay", dueDate: due)
        context.insert(intention)
        intention.suggestions = suggestions.map { SuggestedActionRecord(kind: $0, label: $0, selected: true) }
        return intention
    }

    private var service: ActionService {
        ActionService(context: context, writer: writer,
                      plans: PlanService(context: context, planner: FailingPlanner()))
    }

    @Test func draftsShowExactlyWhatWillBeWritten() {
        let drafts = ActionService.drafts(for: essay())
        #expect(drafts.map(\.kind) == [.calendarEvent, .reminder, .plan])
        #expect(drafts[0].title == "Due: Social capital essay")
        #expect(drafts[0].allDay)
        let check1 = drafts.allSatisfy { $0.blocker == nil }
        #expect(check1)
    }

    @Test func calendarNeedsADate() {
        let drafts = ActionService.drafts(for: essay(withDate: false))
        let check2 = drafts.first { $0.kind == .calendarEvent }?.blocker != nil
        #expect(check2)
    }

    @Test func uncheckedSuggestionsAreLeftOut() {
        let intention = essay()
        var s = intention.suggestions
        s[1].selected = false
        intention.suggestions = s
        #expect(ActionService.drafts(for: intention).map(\.kind) == [.calendarEvent, .plan])
    }

    @Test func performWritesAndRecordsEachAction() async {
        let intention = essay()
        let outcome = await service.perform(ActionService.drafts(for: intention), for: intention)
        #expect(outcome.done.count == 3)
        #expect(outcome.failed.isEmpty)
        #expect(writer.events.count == 1 && writer.reminders.count == 1)
        #expect((intention.steps ?? []).count == 6)   // template plan for an assignment
        #expect((intention.actions ?? []).count == 3)
    }

    @Test func deniedAccessIsReportedNotThrown() async {
        writer.allow = false
        let intention = essay(suggestions: ["addToCalendar"])
        let outcome = await service.perform(ActionService.drafts(for: intention), for: intention)
        #expect(outcome.done.isEmpty)
        #expect(outcome.failed.count == 1)
    }

    @Test func undoRemovesTheWrite() async throws {
        let intention = essay(suggestions: ["addToCalendar", "makePlan"])
        let outcome = await service.perform(ActionService.drafts(for: intention), for: intention)
        for record in outcome.done { try await service.undo(record) }
        #expect(writer.removed == ["e0"])
        #expect((intention.steps ?? []).isEmpty)
        let allUndone = outcome.done.allSatisfy(\.undone)
        #expect(allUndone)
    }
}
