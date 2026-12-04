import Foundation
import FoundationModels
import SwiftData
import OrielModel

// MARK: - Generated plan

/// A plan of small steps (architecture spec, section 6). Property order is generation order.
@Generable
public struct StepPlan: Sendable {
    @Guide(description: "Small steps in the order to do them. Each fits in one sitting.", .count(3...12))
    public var steps: [PlannedStep]
}

@Generable
public enum StepPhase: String, Sendable, CaseIterable {
    /// First pass through a topic.
    case learn
    /// Going over it again: summaries, flashcards, mind maps.
    case review
    /// Testing yourself: practice questions, past exams, timed answers.
    case practice
}

@Generable
public struct PlannedStep: Sendable {
    @Guide(description: "What to do, starting with a verb, naming the topic or chapter, at most ten words, in the item's language")
    public var title: String
    @Guide(description: "Minutes the step takes", .range(10...90))
    public var minutes: Int
    public var phase: StepPhase
}

// MARK: - Requests

/// Everything a planner may use. Built by PlanService from the intention, its brief,
/// and what Oriel has learned.
public struct PlanRequest: Sendable {
    public var title: String
    public var kind: IntentionKind
    public var isExam: Bool
    public var due: Date?
    public var today: Date
    public var details: [String: String]
    public var brief: StudyBrief?
    /// How many steps fit before the due date at the person's pace.
    public var stepCount: Int
    /// Typical session length, learned from Focus or taken from the brief.
    public var sessionMinutes: Int
    /// Things the person told Oriel, and learned habits, as plain sentences.
    public var notes: [String]

    public var daysLeft: Int? {
        due.map { max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: today),
                                                          to: Calendar.current.startOfDay(for: $0)).day ?? 0) }
    }
}

public protocol Planner: Sendable {
    func plan(_ request: PlanRequest) async throws -> [PlannedStep]
}

// MARK: - On-device planner

public struct OnDevicePlanner: Planner {
    public init() {}

    /// Instructions never contain the person's content; that goes in the prompt.
    static let instructions = """
    You make a study or work plan of small, concrete steps.
    Every step names the exact topic, chapter or part it covers, taken from the material given. Never write a vague step like "review key concepts".
    Order: first learn each topic, then review, then practice. Practice uses past exams only if the person has them; otherwise practice questions they write or find.
    Match the exam format: for multiple choice, practise recognising and quick recall; for written answers and essays, practise writing answers; for oral exams, practise explaining out loud.
    Prefer the study techniques the person likes. Write in the language of the material.
    """

    public func plan(_ request: PlanRequest) async throws -> [PlannedStep] {
        let session = LanguageModelSession(instructions: Self.instructions)
        do {
            return try await session.respond(to: Self.prompt(for: request), generating: StepPlan.self).content.steps
        } catch {
            throw OnDeviceReader.map(error)
        }
    }

    static func prompt(for r: PlanRequest) -> String {
        var p = "Today is \(r.today.formatted(.iso8601.year().month().day())).\n"
        p += "\(r.isExam ? "Exam" : "Task (\(r.kind.rawValue))"): \(r.title)\n"
        if let due = r.due, let days = r.daysLeft {
            p += "Date: \(due.formatted(.iso8601.year().month().day())), \(days) days from today.\n"
        }
        for (key, value) in r.details.sorted(by: { $0.key < $1.key }) { p += "\(key): \(value)\n" }
        if let b = r.brief {
            if b.format != .notSure { p += "Exam format: \(b.format.promptName).\n" }
            if !b.topicList.isEmpty { p += "Topics: \(b.topicList.joined(separator: "; ")).\n" }
            p += b.hasPastExams ? "The person has past exams to practise with.\n" : "The person has no past exams.\n"
            if !b.techniques.isEmpty { p += "They like to study with: \(b.techniques.map(\.promptName).joined(separator: ", ")).\n" }
            if !b.materialText.isEmpty { p += "\nMaterial (syllabus or notes):\n\(b.materialText)\n" }
            if !b.pastExamText.isEmpty { p += "\nFrom their past exams:\n\(String(b.pastExamText.prefix(1_200)))\n" }
        }
        if !r.notes.isEmpty { p += "\nAbout how they work: \(r.notes.joined(separator: " "))\n" }
        p += "\nMake about \(r.stepCount) steps of about \(r.sessionMinutes) minutes each."
        return p
    }
}

extension StudyBrief.Format {
    var promptName: String {
        switch self {
        case .multipleChoice: "multiple choice"
        case .written: "written answers"
        case .essay: "essay"
        case .oral: "oral"
        case .practical: "practical"
        case .notSure: "not known"
        }
    }
}

extension StudyBrief.Technique {
    var promptName: String {
        switch self {
        case .summaries: "writing summaries"
        case .flashcards: "flashcards"
        case .practiceQuestions: "practice questions"
        case .mindMaps: "mind maps"
        case .explainOutLoud: "explaining it out loud"
        case .rereading: "rereading notes"
        }
    }
}

// MARK: - Template planner

/// Used when the model is unavailable or fails. With a brief, it still plans by topic.
public struct TemplatePlanner: Planner {
    public init() {}

    public func plan(_ r: PlanRequest) async throws -> [PlannedStep] {
        func s(_ t: String, _ m: Int, _ phase: StepPhase) -> PlannedStep { PlannedStep(title: t, minutes: m, phase: phase) }
        let m = r.sessionMinutes

        if let brief = r.brief, r.isExam || !brief.topicList.isEmpty {
            let topics = brief.topicList.isEmpty ? [r.title] : brief.topicList
            var steps = topics.map { s(String(localized: "Study \($0)"), m, .learn) }
            let review = brief.techniques.contains(.flashcards) ? String(localized: "Make flashcards: \(topics.prefix(3).joined(separator: ", "))")
                : brief.techniques.contains(.mindMaps) ? String(localized: "Draw a mind map of all the topics")
                : String(localized: "Write a one-page summary of each topic")
            steps.append(s(review, m, .review))
            steps.append(brief.hasPastExams
                         ? s(String(localized: "Do a past exam, timed"), max(m, 45), .practice)
                         : s(String(localized: "Write and answer ten practice questions"), m, .practice))
            steps.append(s(String(localized: "Go over the questions you got wrong"), max(15, m / 2), .practice))
            return Array(steps.prefix(max(r.stepCount, 4)))
        }

        func l(_ t: String.LocalizationValue, _ m: Int, _ p: StepPhase = .learn) -> PlannedStep { s(String(localized: t), m, p) }
        return switch r.kind {
        case .assignment: [
            l("Reread the brief and mark what’s asked", 10),
            l("Find three sources", 30),
            l("Write a rough outline", 20),
            l("Draft the first section", 30, .review),
            l("Finish the draft", 45, .review),
            l("Read it once and fix", 20, .practice)
        ]
        case .deadline: [l("Check exactly what’s needed", 10), l("Gather what’s needed", 20), l("Do it and send it", 30, .practice)]
        case .bill: [l("Check the amount and the due date", 10), l("Pay it", 10, .practice)]
        case .event: [l("Check the time and place", 10), l("Prepare what you need to bring", 15, .review)]
        case .idea, .note: [l("Write down the first small move", 10), l("Do that move", 20), l("Decide what comes next", 10, .review)]
        }
    }
}

// MARK: - Saving a plan

@MainActor
public final class PlanService {
    private let context: ModelContext
    private let planner: Planner
    private let fallback: Planner
    private let now: () -> Date

    public init(context: ModelContext,
                planner: Planner = OnDevicePlanner(),
                fallback: Planner = TemplatePlanner(),
                now: @escaping () -> Date = Date.init) {
        self.context = context
        self.planner = planner
        self.fallback = fallback
        self.now = now
    }

    /// Replaces any unfinished steps with a new plan and puts each step on a day.
    /// `busy` is the person's calendar (from OrielActions.CalendarReader) when they allowed it.
    @discardableResult
    public func makePlan(for intention: Intention, busy: [DateInterval] = []) async -> [Step] {
        let today = now()
        let memory = MemoryService(context: context)
        let brief = intention.brief
        let session = brief.map { _ in memory.typicalSessionMinutes() ?? 30 } ?? 25
        let perDay = brief?.minutesPerDay ?? 60

        // How many steps fit: days left × time per day ÷ session length, within 3…12.
        let days = intention.dueDate.map {
            max(1, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: today),
                                                   to: Calendar.current.startOfDay(for: $0)).day ?? 1)
        } ?? 7
        let fit = (days * perDay) / max(session, 10)
        let stepCount = brief == nil ? 5 : min(12, max(3, fit))

        let request = PlanRequest(
            title: intention.title, kind: intention.kind, isExam: intention.isExam,
            due: intention.dueDate, today: today, details: intention.fields, brief: brief,
            stepCount: stepCount, sessionMinutes: session,
            notes: memory.toldNotes() + memory.habitNotes()
        )

        var planned: [PlannedStep]
        do {
            planned = try await planner.plan(request)
            if planned.isEmpty { planned = try await fallback.plan(request) }
        } catch {
            planned = (try? await fallback.plan(request)) ?? []
        }
        // Learn first, then review, then practice, whatever order the model used.
        let rank: [StepPhase: Int] = [.learn: 0, .review: 1, .practice: 2]
        planned = planned.enumerated()
            .sorted { (rank[$0.element.phase]!, $0.offset) < (rank[$1.element.phase]!, $1.offset) }
            .map(\.element)

        for step in (intention.steps ?? []) where step.doneAt == nil { context.delete(step) }
        let start = (intention.steps ?? []).filter { $0.doneAt != nil }.count
        let times = StudyScheduler.schedule(
            planned.map { .init(minutes: min(max($0.minutes, 5), 90)) },
            now: today, due: intention.dueDate, minutesPerDay: perDay,
            busy: (brief?.useCalendar ?? false) ? busy : [],
            window: memory.studyWindow() ?? .day
        )
        let steps = planned.enumerated().map { index, p in
            let step = Step(title: p.title, minutes: min(max(p.minutes, 5), 90), order: start + index)
            step.phaseRaw = p.phase.rawValue
            step.scheduledFor = times[index]
            context.insert(step)
            step.intention = intention
            return step
        }
        intention.updatedAt = today
        try? context.save()
        return steps
    }

    /// Undo for a plan: removes the steps that aren't done yet.
    public func removePlan(from intention: Intention) {
        for step in (intention.steps ?? []) where step.doneAt == nil { context.delete(step) }
        try? context.save()
    }
}
