import Foundation
import SwiftData
import Testing
@testable import OrielIntelligence
@testable import OrielModel

// MARK: - What Now shows

@Suite("Use cases: the next step on Now")
@MainActor
struct NowUseCaseTests {
    let container: ModelContainer
    let context: ModelContext
    let now = Date()

    init() throws { container = try OrielStore.makeContainer(.inMemory); context = container.mainContext }

    @discardableResult
    private func thing(_ title: String, _ kind: IntentionKind = .assignment, inDays: Int?, steps: [String] = []) -> Intention {
        let i = Intention(kind: kind, title: title, dueDate: inDays.map { now.addingTimeInterval(Double($0) * 86_400) })
        context.insert(i)
        for (n, t) in steps.enumerated() {
            let s = Step(title: t, minutes: 20, order: n); context.insert(s); s.intention = i
        }
        return i
    }

    private func all() -> [Intention] { (try? context.fetch(FetchDescriptor<Intention>())) ?? [] }

    @Test func overdueComesFirst() {
        thing("Essay", inDays: 5, steps: ["Outline"])
        thing("Late form", .deadline, inDays: -1, steps: ["Fill it in"])
        let next = NextStepEngine.next(all(), now: now)
        #expect(next?.intention.title == "Late form")
        #expect(next?.reason == "Overdue")
    }

    @Test func stepPlannedForTodayBeatsAnEarlierDeadline() {
        thing("Bill", .bill, inDays: 2, steps: ["Pay it"])
        let exam = thing("Exam", .event, inDays: 10, steps: ["Study kinship"])
        exam.steps?.first?.scheduledFor = now
        #expect(NextStepEngine.next(all(), now: now)?.intention.title == "Exam")
    }

    @Test func futurePlannedStepSaysWhen() throws {
        let exam = thing("Exam", .event, inDays: 10, steps: ["Study kinship"])
        exam.steps?.first?.scheduledFor = now.addingTimeInterval(2 * 86_400)
        let reason = try #require(NextStepEngine.next(all(), now: now)?.reason)
        #expect(reason.hasPrefix("Planned for"))
    }

    @Test func examWithoutPlanIsComingUpNotNext() {
        thing("Examen antropologia", .event, inDays: 10)
        #expect(NextStepEngine.next(all(), now: now) == nil)
        #expect(NextStepEngine.comingUp(all(), now: now).map(\.title) == ["Examen antropologia"])
    }

    @Test func pastExamIsGone() {
        thing("Old exam", .event, inDays: -2, steps: ["Study"])
        #expect(NextStepEngine.next(all(), now: now) == nil)
    }

    @Test func comingUpLooksTwoWeeksAhead() {
        thing("Soon", .event, inDays: 13)
        thing("Later", .event, inDays: 20)
        thing("Done before", .event, inDays: -1)
        #expect(NextStepEngine.comingUp(all(), now: now).map(\.title) == ["Soon"])
    }

    @Test func notNowHidesOnlyThatStep() {
        let essay = thing("Essay", inDays: 3, steps: ["Outline", "Draft"])
        essay.steps?.sorted { $0.order < $1.order }.first?.skippedUntil = now.addingTimeInterval(3600)
        #expect(NextStepEngine.next(all(), now: now)?.step?.title == "Draft")
    }

    @Test func notNowExpires() {
        let essay = thing("Essay", inDays: 3, steps: ["Outline"])
        essay.steps?.first?.skippedUntil = now.addingTimeInterval(-60)
        #expect(NextStepEngine.next(all(), now: now)?.step?.title == "Outline")
    }

    @Test func finishedPlanLeavesNow() {
        let essay = thing("Essay", inDays: 3, steps: ["Outline"])
        essay.steps?.first?.doneAt = now
        #expect(NextStepEngine.next(all(), now: now) == nil)
    }

    @Test func notesAndIdeasWithoutStepsNeverAppear() {
        thing("Hola", .note, inDays: nil)
        thing("Podcast", .idea, inDays: nil)
        #expect(NextStepEngine.next(all(), now: now) == nil)
    }

    @Test("Reasons read naturally", arguments: [(0, "Due today"), (1, "Due tomorrow"), (3, "Due in 3 days"), (-2, "Overdue")])
    func reasons(_ days: Int, _ text: String) {
        let due = Calendar.current.date(byAdding: .day, value: days, to: now)
        #expect(NextStepEngine.reason(for: due, now: now, calendar: .current) == text)
    }

    @Test func noDateReason() {
        #expect(NextStepEngine.reason(for: nil, now: now, calendar: .current).hasPrefix("No date"))
    }
}

// MARK: - Putting study sessions on days

@Suite("Use cases: fitting study into your days")
struct SchedulingUseCaseTests {
    let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Madrid")!; return c
    }()
    func at(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }
    func items(_ minutes: [Int]) -> [StudyScheduler.Item] { minutes.map { .init(minutes: $0) } }

    @Test func examTomorrowMeansEverythingToday() {
        let times = StudyScheduler.schedule(items([30, 30]), now: at(4, 9), due: at(5, 9), minutesPerDay: 60, busy: [], calendar: calendar)
        let check2 = times.compactMap { $0 }.allSatisfy { calendar.component(.day, from: $0) == 4 }
        #expect(check2)
    }

    @Test func noDueDateSpreadsOverTwoWeeks() {
        let times = StudyScheduler.schedule(items(Array(repeating: 30, count: 14)), now: at(4, 8), due: nil,
                                            minutesPerDay: 30, busy: [], calendar: calendar)
        let last = times.compactMap { $0 }.max()!
        #expect(calendar.component(.day, from: last) == 17)
    }

    @Test func aFullyBusyDayIsSkipped() {
        let busy = [DateInterval(start: at(5, 0), end: at(5, 23, 59))]
        let times = StudyScheduler.schedule(items([30]), now: at(4, 22), due: at(10, 9), minutesPerDay: 60, busy: busy, calendar: calendar)
        let start = times.first!!
        #expect(calendar.component(.day, from: start) == 6)
    }

    @Test func dailyLimitIsRespected() {
        let times = StudyScheduler.schedule(items([30, 30, 30]), now: at(4, 8), due: at(5, 9), minutesPerDay: 60, busy: [], calendar: calendar)
        let check3 = times.compactMap { $0 }.count == 2
        #expect(check3)          // only 60 minutes fit before the exam
        #expect(times.last! == nil)
    }

    @Test func aLongStepStillFitsOnAnEmptyDay() {
        let times = StudyScheduler.schedule(items([90]), now: at(4, 8), due: at(8, 9), minutesPerDay: 30, busy: [], calendar: calendar)
        #expect(times.first! != nil)
    }

    @Test func eveningPeopleGetEveningSessions() {
        let times = StudyScheduler.schedule(items([45]), now: at(4, 8), due: at(8, 9), minutesPerDay: 60, busy: [],
                                            window: .evening, calendar: calendar)
        #expect(calendar.component(.hour, from: times.first!!) >= 18)
    }

    @Test func breathingRoomAfterAClass() {
        let busy = [DateInterval(start: at(4, 9), end: at(4, 11))]
        let times = StudyScheduler.schedule(items([30]), now: at(4, 9), due: at(5, 9), minutesPerDay: 60, busy: busy, calendar: calendar)
        #expect(times.first!! >= at(4, 11, 10))
    }

    @Test func fitsBetweenTwoEvents() {
        let busy = [DateInterval(start: at(4, 9), end: at(4, 10)), DateInterval(start: at(4, 11, 30), end: at(4, 20))]
        let times = StudyScheduler.schedule(items([45]), now: at(4, 8, 50), due: at(5, 9), minutesPerDay: 60, busy: busy, calendar: calendar)
        let start = times.first!!
        #expect(start >= at(4, 10, 10) && start <= at(4, 10, 35))
    }

    @Test func nothingToScheduleIsFine() {
        #expect(StudyScheduler.schedule([], now: at(4, 9), due: nil, minutesPerDay: 60, busy: [], calendar: calendar).isEmpty)
    }
}

// MARK: - Planning with the brief

@Suite("Use cases: making a study plan")
@MainActor
struct PlanUseCaseTests {
    let container: ModelContainer
    let context: ModelContext
    init() throws { container = try OrielStore.makeContainer(.inMemory); context = container.mainContext }

    /// Records the request and returns fixed steps, in a deliberately wrong phase order.
    final class RecordingPlanner: Planner, @unchecked Sendable {
        var request: PlanRequest?
        func plan(_ request: PlanRequest) async throws -> [PlannedStep] {
            self.request = request
            return [PlannedStep(title: "Past exam 2024", minutes: 60, phase: .practice),
                    PlannedStep(title: "Study kinship", minutes: 30, phase: .learn),
                    PlannedStep(title: "Flashcards kinship", minutes: 20, phase: .review)]
        }
    }

    private func exam(inDays days: Int = 10) -> Intention {
        let i = Intention(kind: .event, title: "Examen antropologia", dueDate: Date().addingTimeInterval(Double(days) * 86_400))
        context.insert(i)
        return i
    }

    @Test func briefReachesThePlanner() async {
        let i = exam()
        var brief = StudyBrief()
        brief.format = .written
        brief.topics = "kinship; rituals"
        brief.materialText = "Tema 1. Parentesco"
        brief.techniques = [.flashcards]
        brief.minutesPerDay = 60
        i.brief = brief
        let planner = RecordingPlanner()
        await PlanService(context: context, planner: planner).makePlan(for: i)
        let prompt = OnDevicePlanner.prompt(for: planner.request!)
        #expect(prompt.contains("Exam format: written answers"))
        #expect(prompt.contains("Topics: kinship; rituals"))
        #expect(prompt.contains("Tema 1. Parentesco"))
        #expect(prompt.contains("no past exams"))
        #expect(prompt.contains("flashcards"))
    }

    @Test func stepsGoLearnReviewPractice() async {
        let i = exam()
        i.brief = StudyBrief()
        let steps = await PlanService(context: context, planner: RecordingPlanner()).makePlan(for: i)
        #expect(steps.map(\.phaseRaw) == ["learn", "review", "practice"])
        let check4 = steps.allSatisfy { $0.scheduledFor != nil }
        #expect(check4)
    }

    @Test("Step count follows days and time", arguments: [(2, 30, 3), (10, 60, 12), (5, 60, 10)])
    func stepCount(_ days: Int, _ perDay: Int, _ expected: Int) async {
        let i = exam(inDays: days)
        var brief = StudyBrief(); brief.minutesPerDay = perDay
        i.brief = brief
        let planner = RecordingPlanner()
        await PlanService(context: context, planner: planner).makePlan(for: i)
        #expect(planner.request?.stepCount == expected)
    }

    @Test func doneStepsSurviveReplanning() async {
        let i = exam()
        let done = Step(title: "Already read chapter 1", minutes: 30, order: 0)
        done.doneAt = .now
        context.insert(done); done.intention = i
        let open = Step(title: "Old open step", minutes: 30, order: 1)
        context.insert(open); open.intention = i
        await PlanService(context: context, planner: RecordingPlanner()).makePlan(for: i)
        let titles = (i.steps ?? []).map(\.title)
        #expect(titles.contains("Already read chapter 1"))
        #expect(!titles.contains("Old open step"))
    }

    @Test func templateWithoutTopicsUsesTheTitle() async throws {
        let request = PlanRequest(title: "Examen antropologia", kind: .event, isExam: true, due: nil, today: .now,
                                  details: [:], brief: StudyBrief(), stepCount: 5, sessionMinutes: 30, notes: [])
        let steps = try await TemplatePlanner().plan(request)
        #expect(steps.first?.title == "Study Examen antropologia")
        let check5 = steps.contains { $0.title.contains("practice questions") }
        #expect(check5)   // no past exams
    }

    @Test("Template plans exist for every kind", arguments: IntentionKind.allCases)
    func templates(_ kind: IntentionKind) async throws {
        let request = PlanRequest(title: "X", kind: kind, isExam: false, due: nil, today: .now,
                                  details: [:], brief: nil, stepCount: 5, sessionMinutes: 25, notes: [])
        #expect(try await TemplatePlanner().plan(request).count >= 2)
    }

    @Test("Exams are recognised", arguments: [
        ("Examen antropologia", true), ("Parcial de estadística", true), ("Final exam biology", true),
        ("Quiz chapter 3", true), ("Dentist", false), ("Cena con Ana", false)
    ])
    func examDetection(_ title: String, _ isExam: Bool) {
        #expect(Intention(kind: .event, title: title).isExam == isExam)
    }

    @Test("Topics split on commas, semicolons and lines", arguments: [
        ("kinship, rituals, fieldwork", 3), ("Tema 1; Tema 2", 2), ("a\nb\nc\nd", 0), ("Parentesco\nRituales", 2), ("", 0)
    ])
    func topics(_ text: String, _ count: Int) {
        var b = StudyBrief(); b.topics = text
        #expect(b.topicList.count == count)   // single letters are ignored
    }

    @Test func briefRoundTripsOnTheIntention() {
        let i = exam()
        var b = StudyBrief(); b.format = .oral; b.hasPastExams = true; b.minutesPerDay = 90
        i.brief = b
        #expect(i.brief == b)
    }

    @Test func longMaterialIsCondensedKeepingHeadings() {
        let filler = String(repeating: "texto de relleno ", count: 400)
        let material = "Tema 1. Parentesco\n" + filler + "\nTema 7. Rituales funerarios\n" + filler
        let condensed = MaterialReader.condense(material)
        #expect(condensed.count <= StudyBrief.materialLimit)
        #expect(condensed.contains("Tema 7. Rituales funerarios"))
    }

    @Test func shortMaterialIsKept() {
        #expect(MaterialReader.condense("Tema 1\nTema 2") == "Tema 1\nTema 2")
    }
}

// MARK: - Learning how you study

@Suite("Use cases: learning your habits")
@MainActor
struct HabitUseCaseTests {
    let container: ModelContainer
    let context: ModelContext
    init() throws { container = try OrielStore.makeContainer(.inMemory); context = container.mainContext }

    private func doneSteps(atHours hours: [Int], focused: Int = 0, phase: String = "") {
        for (n, h) in hours.enumerated() {
            let s = Step(title: "S\(n)", minutes: 30, order: n)
            s.doneAt = Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: .now)
            s.focusedMinutes = focused
            s.phaseRaw = phase
            context.insert(s)
        }
    }

    @Test func morningPerson() {
        doneSteps(atHours: [8, 9, 10, 9, 11])
        let m = MemoryService(context: context); m.learnStudyHabits()
        #expect(m.studyWindow() == .morning)
    }

    @Test func noPatternNoMemory() {
        doneSteps(atHours: [8, 14, 20, 9, 15])
        let m = MemoryService(context: context); m.learnStudyHabits()
        #expect(m.studyWindow() == nil)
    }

    @Test func tooFewStepsToTell() {
        doneSteps(atHours: [20, 21, 22])
        let m = MemoryService(context: context); m.learnStudyHabits()
        #expect(m.studyWindow() == nil)
    }

    @Test func sessionLengthNeedsFourSessions() {
        doneSteps(atHours: [8, 14, 20], focused: 40)
        let m = MemoryService(context: context); m.learnStudyHabits()
        #expect(m.typicalSessionMinutes() == nil)
    }

    @Test func sessionLengthRoundsToFive() {
        doneSteps(atHours: [8, 14, 20, 9], focused: 37)
        let m = MemoryService(context: context); m.learnStudyHabits()
        #expect(m.typicalSessionMinutes() == 35)
    }

    @Test func habitUpdatesInsteadOfDuplicating() throws {
        doneSteps(atHours: [20, 21, 22, 20, 21])
        let m = MemoryService(context: context)
        m.learnStudyHabits(); m.learnStudyHabits()
        let windows = try context.fetch(FetchDescriptor<Memory>()).filter { $0.key.hasPrefix("habit.window.") }
        #expect(windows.count == 1)
    }

    @Test func switchedOffHabitStaysOff() throws {
        doneSteps(atHours: [20, 21, 22, 20, 21])
        let m = MemoryService(context: context)
        m.learnStudyHabits()
        try context.fetch(FetchDescriptor<Memory>()).first { $0.key.hasPrefix("habit.window.") }?.enabled = false
        m.learnStudyHabits()
        #expect(m.studyWindow() == nil)
    }

    @Test func putOffReviewSteps() {
        for n in 0..<3 {
            let s = Step(title: "Review \(n)", minutes: 30, order: n)
            s.phaseRaw = "review"; s.skipCount = 2
            context.insert(s)
        }
        let m = MemoryService(context: context); m.learnStudyHabits()
        let check6 = m.habitNotes().contains { $0.contains("review") }
        #expect(check6)
    }

    @Test func techniquesAreRememberedAndReplaced() {
        let m = MemoryService(context: context)
        m.rememberTechniques([.flashcards, .mindMaps])
        #expect(m.preferredTechniques() == [.flashcards, .mindMaps])
        m.rememberTechniques([.practiceQuestions])
        #expect(m.preferredTechniques() == [.practiceQuestions])
        m.rememberTechniques([])
        #expect(m.preferredTechniques().isEmpty)
    }

    @Test func typedMemoriesAndHabitsStaySeparate() {
        let m = MemoryService(context: context)
        m.remember("Trabajo mejor después de comer")
        m.rememberTechniques([.flashcards])
        #expect(m.toldNotes() == ["Trabajo mejor después de comer"])
        #expect(m.habitNotes().count == 1)
    }

    @Test func emptyMemoryIsIgnored() throws {
        MemoryService(context: context).remember("   ")
        #expect(try context.fetchCount(FetchDescriptor<Memory>()) == 0)
    }
}

// MARK: - Ask

@Suite("Use cases: asking about your things")
@MainActor
struct AskUseCaseTests {
    let container: ModelContainer
    let now = Date()

    init() throws { container = try OrielStore.makeContainer(.inMemory) }

    private func add(_ title: String, _ kind: IntentionKind, inDays: Int?, archived: Bool = false) {
        let i = Intention(kind: kind, title: title, dueDate: inDays.map { now.addingTimeInterval(Double($0) * 86_400 + 60) })
        i.archived = archived
        container.mainContext.insert(i)
    }

    private func search(_ query: String, days: Int = 0) -> [String] {
        SearchThingsTool.search(container: container, arguments: .init(query: query, withinDays: days), now: now)
    }

    @Test func thisMonthFindsTheExam() {
        add("Examen antropologia", .event, inDays: 10)
        #expect(search("month").count == 1)          // seen on device: searched for the word "month"
    }

    @Test func thisWeekLeavesItOut() {
        add("Examen antropologia", .event, inDays: 10)
        #expect(search("this week").isEmpty)
    }

    @Test func spanishTimeWords() {
        add("Examen antropologia", .event, inDays: 3)
        #expect(search("esta semana").count == 1)
        #expect(search("mañana").isEmpty)
    }

    @Test func subjectWordsIgnoreAccents() {
        add("Examen antropología", .event, inDays: 10)
        #expect(search("antropologia").count == 1)
    }

    @Test func subjectMissFallsBackToTheTimeWindow() {
        add("Examen antropologia", .event, inDays: 5)
        #expect(search("essay", days: 7).count == 1)
    }

    @Test func subjectMissWithoutWindowFindsNothing() {
        add("Examen antropologia", .event, inDays: 5)
        #expect(search("essay").isEmpty)
    }

    @Test func archivedThingsAreLeftOut() {
        add("Old bill", .bill, inDays: 2, archived: true)
        #expect(search("").isEmpty)
    }

    @Test func atMostEightLines() {
        for n in 0..<12 { add("Thing \(n)", .deadline, inDays: n) }
        #expect(search("").count == 8)
    }

    @Test func linesSayDatesLikePeople() throws {
        add("Examen antropologia", .event, inDays: 10)
        let line = try #require(search("examen").first)
        #expect(line.contains("in 10 days"))
        #expect(!line.contains("2026-"))
    }

    @Test func soonestFirst() {
        add("Later", .deadline, inDays: 9)
        add("Sooner", .deadline, inDays: 2)
        #expect(search("").first?.contains("Sooner") == true)
    }
}
