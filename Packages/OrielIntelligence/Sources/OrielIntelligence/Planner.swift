import Foundation
import FoundationModels
import SwiftData
import OrielModel

// MARK: - Generated plan

/// A plan of small steps (architecture spec, section 6). Property order is generation order.
@Generable
public struct StepPlan: Sendable {
    @Guide(description: "Three to six small steps, in the order to do them. Each fits in one sitting.", .count(3...6))
    public var steps: [PlannedStep]
}

@Generable
public struct PlannedStep: Sendable {
    @Guide(description: "What to do, starting with a verb, at most eight words, in the item's language")
    public var title: String
    @Guide(description: "Minutes the step takes", .range(10...45))
    public var minutes: Int
}

// MARK: - Planners

public protocol Planner: Sendable {
    func plan(title: String, kind: IntentionKind, due: Date?, details: [String: String], today: Date) async throws -> [PlannedStep]
}

/// Plans with the on-device model.
public struct OnDevicePlanner: Planner {
    public init() {}

    static let instructions = """
    You break one task into small, concrete steps a person can start right now.
    Steps are short and start with a verb. The first step is the easiest: under 15 minutes.
    Do not add steps the task doesn't need. Spread the work so it's done before the due date.
    """

    public func plan(title: String, kind: IntentionKind, due: Date?, details: [String: String], today: Date) async throws -> [PlannedStep] {
        let session = LanguageModelSession(instructions: Self.instructions)
        var prompt = "Today is \(today.formatted(.iso8601.year().month().day())).\n"
        prompt += "Task (\(kind.rawValue)): \(title)\n"
        if let due { prompt += "Due: \(due.formatted(.iso8601.year().month().day()))\n" }
        for (key, value) in details.sorted(by: { $0.key < $1.key }) { prompt += "\(key): \(value)\n" }
        do {
            return try await session.respond(to: prompt, generating: StepPlan.self).content.steps
        } catch {
            throw OnDeviceReader.map(error)
        }
    }
}

/// Used when the model is unavailable or fails: a plain, sensible plan per kind.
public struct TemplatePlanner: Planner {
    public init() {}

    public func plan(title: String, kind: IntentionKind, due: Date?, details: [String: String], today: Date) async throws -> [PlannedStep] {
        func s(_ t: String.LocalizationValue, _ m: Int) -> PlannedStep { PlannedStep(title: String(localized: t), minutes: m) }
        return switch kind {
        case .assignment: [
            s("Reread the brief and mark what’s asked", 10),
            s("Find three sources", 30),
            s("Write a rough outline", 20),
            s("Draft the first section", 30),
            s("Finish the draft", 45),
            s("Read it once and fix", 20)
        ]
        case .deadline: [s("Check exactly what’s needed", 10), s("Gather what’s needed", 20), s("Do it and send it", 30)]
        case .bill: [s("Check the amount and the due date", 10), s("Pay it", 10)]
        case .event: [s("Check the time and place", 10), s("Prepare what you need to bring", 15)]
        case .idea, .note: [s("Write down the first small move", 10), s("Do that move", 20), s("Decide what comes next", 10)]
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

    /// Replaces any unfinished steps with a new plan. Done steps are kept.
    @discardableResult
    public func makePlan(for intention: Intention) async -> [Step] {
        let today = now()
        var details = intention.fields
        let told = MemoryService(context: context).toldNotes()
        if !told.isEmpty { details["what the person told you about how they work"] = told.joined(separator: "; ") }
        let planned: [PlannedStep]
        do {
            planned = try await planner.plan(title: intention.title, kind: intention.kind,
                                             due: intention.dueDate, details: details, today: today)
        } catch {
            planned = (try? await fallback.plan(title: intention.title, kind: intention.kind,
                                                due: intention.dueDate, details: intention.fields, today: today)) ?? []
        }

        for step in (intention.steps ?? []) where step.doneAt == nil { context.delete(step) }
        let start = (intention.steps ?? []).filter { $0.doneAt != nil }.count
        let steps = planned.enumerated().map { index, p in
            let step = Step(title: p.title, minutes: min(max(p.minutes, 5), 60), order: start + index)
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
