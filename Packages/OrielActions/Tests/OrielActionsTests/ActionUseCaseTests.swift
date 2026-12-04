import Foundation
import SwiftData
import Testing
@testable import OrielActions
@testable import OrielIntelligence
@testable import OrielModel

/// Use cases: adding things to Calendar and Reminders, and taking them back.
@Suite("Use cases: Calendar, Reminders and undo")
@MainActor
struct ActionUseCaseTests {
    let container: ModelContainer
    let context: ModelContext
    let writer = FakeWriter()

    init() throws { container = try OrielStore.makeContainer(.inMemory); context = container.mainContext }

    private var service: ActionService {
        ActionService(context: context, writer: writer, plans: PlanService(context: context, planner: FailingPlanner()))
    }

    private func intention(_ kind: IntentionKind, _ title: String, due: Date?, _ kinds: [String]) -> Intention {
        let i = Intention(kind: kind, title: title, dueDate: due)
        context.insert(i)
        i.suggestions = kinds.map { SuggestedActionRecord(kind: $0, label: $0, selected: true) }
        return i
    }

    private var dentistTime: Date { Calendar.current.date(bySettingHour: 10, minute: 30, second: 0, of: .now.addingTimeInterval(86_400 * 3))! }

    @Test func anEventKeepsItsOwnTitleAndTime() throws {
        let draft = try #require(ActionService.drafts(for: intention(.event, "Dentist", due: dentistTime, ["addToCalendar"])).first)
        #expect(draft.title == "Dentist")
        #expect(!draft.allDay)
    }

    @Test func aDeadlineBecomesAnAllDayDueEntry() throws {
        let due = Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: .now.addingTimeInterval(86_400 * 5))!
        let draft = try #require(ActionService.drafts(for: intention(.deadline, "Renew ID", due: due, ["addToCalendar"])).first)
        #expect(draft.title == "Due: Renew ID")
        #expect(draft.allDay)
    }

    @Test func aReminderWithoutADateIsFine() throws {
        let draft = try #require(ActionService.drafts(for: intention(.bill, "Pay electricity", due: nil, ["addReminder"])).first)
        #expect(draft.blocker == nil)
    }

    @Test func unknownSuggestionKindsAreIgnored() {
        #expect(ActionService.drafts(for: intention(.note, "X", due: nil, ["sendEmail"])).isEmpty)
    }

    @Test func blockedDraftsAreNotWritten() async {
        let i = intention(.bill, "Pay electricity", due: nil, ["addToCalendar", "addReminder"])
        let outcome = await service.perform(ActionService.drafts(for: i), for: i)
        #expect(writer.events.isEmpty)
        #expect(writer.reminders.count == 1)
        #expect(outcome.done.count == 1)
    }

    @Test func undoTwiceIsHarmless() async throws {
        let i = intention(.event, "Dentist", due: dentistTime, ["addToCalendar"])
        let outcome = await service.perform(ActionService.drafts(for: i), for: i)
        let record = try #require(outcome.done.first)
        try await service.undo(record)
        try await service.undo(record)
        #expect(writer.removed.count == 1)
    }

    @Test func studySessionsGoInTheCalendarWithUndo() async throws {
        let i = intention(.event, "Examen antropologia", due: .now.addingTimeInterval(86_400 * 10), [])
        for n in 0..<3 {
            let s = Step(title: "Study topic \(n)", minutes: 30, order: n)
            s.scheduledFor = .now.addingTimeInterval(86_400 * Double(n + 1))
            context.insert(s); s.intention = i
        }
        let unscheduled = Step(title: "No slot", minutes: 30, order: 3)
        context.insert(unscheduled); unscheduled.intention = i
        let done = Step(title: "Done already", minutes: 30, order: 4)
        done.scheduledFor = .now; done.doneAt = .now
        context.insert(done); done.intention = i

        let added = await service.addStudySessions(for: i)
        #expect(added == 3)
        let check1 = writer.events.values.allSatisfy { $0.hasPrefix("Study: ") }
        #expect(check1)
        #expect((i.actions ?? []).count == 3)
        for record in i.actions ?? [] { try await service.undo(record) }
        #expect(writer.removed.count == 3)
    }

    @Test func studySessionsNeedCalendarAccess() async {
        writer.allow = false
        let i = intention(.event, "Exam", due: .now.addingTimeInterval(86_400 * 10), [])
        let s = Step(title: "Study", minutes: 30, order: 0); s.scheduledFor = .now.addingTimeInterval(86_400)
        context.insert(s); s.intention = i
        #expect(await service.addStudySessions(for: i) == 0)
    }

    @Test func confirmedChoicesTeachOriel() async {
        for _ in 0..<3 {
            let i = intention(.assignment, "Essay", due: .now.addingTimeInterval(86_400 * 7), ["addToCalendar", "addReminder"])
            var s = i.suggestions; s[1].selected = false; i.suggestions = s
            _ = await service.perform(ActionService.drafts(for: i), for: i)
        }
        let memory = MemoryService(context: context)
        memory.learnFromChoices()
        #expect(memory.prefersWithout("addReminder"))
    }
}
