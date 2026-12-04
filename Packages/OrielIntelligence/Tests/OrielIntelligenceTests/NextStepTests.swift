import Foundation
import SwiftData
import Testing
@testable import OrielIntelligence
@testable import OrielModel

@MainActor
struct NextStepTests {
    let context: ModelContext
    let now = ISO8601DateFormatter().date(from: "2026-12-04T10:00:00Z")!

    init() throws {
        context = try OrielStore.makeContainer(.inMemory).mainContext
    }

    private func intention(_ title: String, _ kind: IntentionKind = .assignment, dueInDays: Int?, steps: [String] = []) -> Intention {
        let due = dueInDays.map { now.addingTimeInterval(Double($0) * 86_400) }
        let i = Intention(kind: kind, title: title, dueDate: due)
        context.insert(i)
        for (n, t) in steps.enumerated() {
            let s = Step(title: t, minutes: 15, order: n)
            context.insert(s)
            s.intention = i
        }
        return i
    }

    @Test func soonestDueComesFirst() {
        let later = intention("Essay", dueInDays: 14, steps: ["Outline"])
        let sooner = intention("Lab report", dueInDays: 2, steps: ["Collect data"])
        let next = NextStepEngine.next([later, sooner], now: now)
        #expect(next?.intention.title == "Lab report")
        #expect(next?.step?.title == "Collect data")
        #expect(next?.reason == "Due in 2 days")
    }

    @Test func undatedComesLast() {
        let undated = intention("Podcast idea", .idea, dueInDays: nil, steps: ["Write the first episode list"])
        let dated = intention("Essay", dueInDays: 30, steps: ["Outline"])
        #expect(NextStepEngine.next([undated, dated], now: now)?.intention.title == "Essay")
    }

    @Test func doneAndSkippedStepsAreSkipped() {
        let essay = intention("Essay", dueInDays: 5, steps: ["Read brief", "Outline", "Draft"])
        let steps = (essay.steps ?? []).sorted { $0.order < $1.order }
        steps[0].doneAt = now
        steps[1].skippedUntil = now.addingTimeInterval(3600)
        #expect(NextStepEngine.next([essay], now: now)?.step?.title == "Draft")
    }

    @Test func eventsArchivedAndFinishedAreLeftOut() {
        let event = intention("Dentist", .event, dueInDays: 1)
        let archived = intention("Old", dueInDays: 1, steps: ["x"])
        archived.archived = true
        let finished = intention("Done", dueInDays: 1, steps: ["x"])
        finished.steps?.first?.doneAt = now
        let note = intention("Note", .note, dueInDays: nil)
        #expect(NextStepEngine.next([event, archived, finished, note], now: now) == nil)
    }

    @Test func anEventWithAStudyPlanShows() {
        let exam = intention("Examen antropologia", .event, dueInDays: 10, steps: ["Organize study materials"])
        #expect(NextStepEngine.next([exam], now: now)?.step?.title == "Organize study materials")
    }

    @Test func aBillWithoutAPlanStillShows() {
        let bill = intention("Electricity", .bill, dueInDays: 0)
        let next = NextStepEngine.next([bill], now: now)
        #expect(next?.step == nil)
        #expect(next?.reason == "Due today")
    }

    @Test func templatePlanFallback() async {
        let essay = intention("Essay", dueInDays: 10)
        let service = PlanService(context: context, planner: AlwaysFails(), now: { now })
        let steps = await service.makePlan(for: essay)
        #expect(steps.count == 6)
        #expect(steps.map(\.order) == Array(0..<6))
    }
}

private struct AlwaysFails: Planner {
    func plan(title: String, kind: IntentionKind, due: Date?, details: [String: String], today: Date) async throws -> [PlannedStep] {
        throw ReadingFailure.unavailable
    }
}
