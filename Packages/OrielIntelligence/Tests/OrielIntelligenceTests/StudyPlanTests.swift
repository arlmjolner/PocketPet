import Foundation
import SwiftData
import Testing
@testable import OrielIntelligence
@testable import OrielModel

struct StudySchedulerTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return c
    }
    func date(_ s: String) -> Date {
        let f = ISO8601DateFormatter(); f.timeZone = calendar.timeZone
        f.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime]
        return f.date(from: s)!
    }

    @Test func spreadsStepsBeforeTheExamAndRespectsDailyTime() {
        let now = date("2026-12-04T10:00:00")
        let exam = date("2026-12-14T09:00:00")
        let items = (0..<6).map { _ in StudyScheduler.Item(minutes: 45) }
        let times = StudyScheduler.schedule(items, now: now, due: exam, minutesPerDay: 60, busy: [], calendar: calendar)
        let placed = times.compactMap { $0 }
        #expect(placed.count == 6)
        // Never on exam day, and no day gets more than one 45-minute step at 60 min/day.
        let check3 = placed.allSatisfy { calendar.startOfDay(for: $0) < calendar.startOfDay(for: exam) }
        #expect(check3)
        let check4 = Set(placed.map { calendar.startOfDay(for: $0) }).count == 6
        #expect(check4)
        // In order.
        #expect(placed == placed.sorted())
    }

    @Test func avoidsBusyTime() {
        let now = date("2026-12-04T08:00:00")
        let busy = [DateInterval(start: date("2026-12-04T09:00:00"), end: date("2026-12-04T13:00:00"))]
        let times = StudyScheduler.schedule([.init(minutes: 30)], now: now, due: date("2026-12-05T09:00:00"),
                                            minutesPerDay: 60, busy: busy, calendar: calendar)
        let start = try! #require(times.first ?? nil)
        #expect(start >= date("2026-12-04T13:10:00"))
    }

    @Test func doesNotScheduleInThePast() {
        let now = date("2026-12-04T20:50:00")
        let times = StudyScheduler.schedule([.init(minutes: 30)], now: now, due: date("2026-12-10T09:00:00"),
                                            minutesPerDay: 60, busy: [], calendar: calendar)
        let start = try! #require(times.first ?? nil)
        #expect(start > now)
        #expect(calendar.component(.day, from: start) == 5)   // too late today, so tomorrow
    }
}

@MainActor
struct StudyPlanTests {
    let container: ModelContainer
    let context: ModelContext
    init() throws { container = try OrielStore.makeContainer(.inMemory); context = container.mainContext }

    @Test func examsAreRecognised() {
        let exam = Intention(kind: .event, title: "Examen antropologia")
        let dentist = Intention(kind: .event, title: "Dentist")
        #expect(exam.isExam)
        #expect(!dentist.isExam)
    }

    @Test func templatePlanUsesTheTopicsAndPastExams() async throws {
        var brief = StudyBrief()
        brief.topics = "kinship, rituals, fieldwork"
        brief.hasPastExams = true
        brief.techniques = [.flashcards]
        let request = PlanRequest(title: "Examen antropologia", kind: .event, isExam: true, due: nil, today: .now,
                                  details: [:], brief: brief, stepCount: 8, sessionMinutes: 30, notes: [])
        let steps = try await TemplatePlanner().plan(request)
        #expect(steps.prefix(3).map(\.title) == ["Study kinship", "Study rituals", "Study fieldwork"])
        let check5 = steps.contains { $0.title.contains("past exam") }
        #expect(check5)
        let check6 = steps.contains { $0.title.contains("flashcards") }
        #expect(check6)
    }

    @Test func learnsEveningStudyAndSessionLength() throws {
        let evening = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: .now)!
        for i in 0..<5 {
            let step = Step(title: "Step \(i)", minutes: 30, order: i)
            step.doneAt = evening
            step.focusedMinutes = 25
            context.insert(step)
        }
        let memory = MemoryService(context: context)
        memory.learnStudyHabits()
        #expect(memory.studyWindow() == .evening)
        #expect(memory.typicalSessionMinutes() == 25)
        #expect(memory.toldNotes().isEmpty)          // habits aren't "told" notes
        #expect(memory.habitNotes().count == 2)
    }
}
