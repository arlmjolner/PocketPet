import Foundation
import SwiftData
import OrielModel

/// What Oriel learns, kept visible and switchable in Memory & brains (UX spec 3.9).
/// Two sources only: plain rules over what the person did, and things they told Oriel.
/// Nothing is learned silently: every memory is a sentence they can read and turn off.
@MainActor
public final class MemoryService {
    private let context: ModelContext

    /// A suggestion kind dropped this many times, and at least this share of the time,
    /// starts unchecked.
    static let minimumDrops = 3
    static let dropShare = 0.75

    public init(context: ModelContext) {
        self.context = context
    }

    // MARK: Reading

    public func enabled() -> [Memory] {
        (try? context.fetch(FetchDescriptor<Memory>(predicate: #Predicate { $0.enabled },
                                                    sortBy: [SortDescriptor(\.createdAt)]))) ?? []
    }

    /// True when an enabled memory says the person usually drops this suggestion kind.
    public func prefersWithout(_ suggestionKind: String) -> Bool {
        let key = Self.skipKey(suggestionKind)
        return enabled().contains { $0.key == key }
    }

    /// Things the person told Oriel, for the planner prompt (never the instructions).
    public func toldNotes() -> [String] {
        enabled().filter { $0.key.isEmpty }.map(\.statement)
    }

    // MARK: Study habits (learned from what the person actually does)

    /// Learned habits as sentences for the planner prompt.
    public func habitNotes() -> [String] {
        enabled().filter { $0.key.hasPrefix("habit.") }.map(\.statement)
    }

    /// Typical Focus session length, once there are enough sessions to tell.
    public func typicalSessionMinutes() -> Int? {
        guard let memory = enabled().first(where: { $0.key.hasPrefix("habit.session:") }) else { return nil }
        return Int(memory.key.dropFirst("habit.session:".count))
    }

    /// The time of day the person usually studies, as a scheduling window.
    public func studyWindow() -> StudyScheduler.Window? {
        guard let memory = enabled().first(where: { $0.key.hasPrefix("habit.window.") }) else { return nil }
        switch memory.key {
        case "habit.window.morning": return .morning
        case "habit.window.afternoon": return .afternoon
        case "habit.window.evening": return .evening
        default: return nil
        }
    }

    /// Saved from plan setup, so the next plan starts with the same choices.
    public func preferredTechniques() -> [StudyBrief.Technique] {
        guard let memory = enabled().first(where: { $0.key.hasPrefix("habit.techniques:") }) else { return [] }
        return memory.key.dropFirst("habit.techniques:".count).split(separator: ",")
            .compactMap { StudyBrief.Technique(rawValue: String($0)) }
    }

    public func rememberTechniques(_ techniques: [StudyBrief.Technique]) {
        let all = (try? context.fetch(FetchDescriptor<Memory>())) ?? []
        for old in all where old.key.hasPrefix("habit.techniques:") { context.delete(old) }
        guard !techniques.isEmpty else { try? context.save(); return }
        let names = techniques.map(\.displayName).joined(separator: ", ")
        context.insert(Memory(statement: String(localized: "You like to study with \(names)."),
                              source: String(localized: "You chose this when making a plan"),
                              key: "habit.techniques:" + techniques.map(\.rawValue).joined(separator: ",")))
        try? context.save()
    }

    /// Call when a step is done or a Focus session ends. Looks at finished steps and
    /// sessions; adds or updates a memory only when the pattern is clear.
    public func learnStudyHabits(calendar: Calendar = .current) {
        let steps = (try? context.fetch(FetchDescriptor<Step>())) ?? []

        // When: at least 5 steps done, 60% of them in one part of the day.
        let hours = steps.compactMap(\.doneAt).map { calendar.component(.hour, from: $0) }
        if hours.count >= 5 {
            let bands: [(String, ClosedRange<Int>, String.LocalizationValue)] = [
                ("morning", 5...12, "You usually study in the morning."),
                ("afternoon", 13...17, "You usually study in the afternoon."),
                ("evening", 18...23, "You usually study in the evening.")
            ]
            for (name, range, sentence) in bands {
                let count = hours.filter { range.contains($0) }.count
                if Double(count) / Double(hours.count) >= 0.6 {
                    replace(prefix: "habit.window.", key: "habit.window.\(name)", statement: String(localized: sentence),
                            source: String(localized: "\(count) of your last \(hours.count) steps"))
                }
            }
        }

        // How long: median of at least 4 Focus sessions, rounded to 5 minutes.
        let sessions = steps.map(\.focusedMinutes).filter { $0 >= 5 }.sorted()
        if sessions.count >= 4 {
            let median = sessions[sessions.count / 2]
            let rounded = max(10, min(90, Int((Double(median) / 5).rounded()) * 5))
            replace(prefix: "habit.session:", key: "habit.session:\(rounded)",
                    statement: String(localized: "Your focus sessions usually last about \(rounded) minutes."),
                    source: String(localized: "From \(sessions.count) Focus sessions"))
        }

        // What gets put off: a phase skipped at least 3 times and more often than done.
        for phase in ["review", "practice"] {
            let ofPhase = steps.filter { $0.phaseRaw == phase }
            let skips = ofPhase.map(\.skipCount).reduce(0, +)
            let done = ofPhase.filter { $0.doneAt != nil }.count
            if skips >= 3 && skips > done {
                let sentence = phase == "review"
                    ? String(localized: "You often put off review steps. Keep them short.")
                    : String(localized: "You often put off practice steps. Keep them short.")
                replace(prefix: "habit.skips.\(phase)", key: "habit.skips.\(phase)", statement: sentence,
                        source: String(localized: "Put off \(skips) times, done \(done)"))
            }
        }
        try? context.save()
    }

    /// One memory per habit: updates it in place (keeping the person's on/off switch).
    private func replace(prefix: String, key: String, statement: String, source: String) {
        let all = (try? context.fetch(FetchDescriptor<Memory>())) ?? []
        let existing = all.filter { $0.key.hasPrefix(prefix) }
        if let first = existing.first {
            first.key = key
            first.statement = statement
            first.source = source
            for extra in existing.dropFirst() { context.delete(extra) }
        } else {
            context.insert(Memory(statement: statement, source: source, key: key))
        }
    }

    // MARK: Learning

    /// Call after Confirm. Looks at every reviewed intention (one that reached Confirm)
    /// and records a memory when a suggestion kind is usually unchecked.
    public func learnFromChoices() {
        let reviewed = ((try? context.fetch(FetchDescriptor<Intention>())) ?? [])
            .filter { !($0.actions ?? []).isEmpty }
        var kept: [String: Int] = [:], dropped: [String: Int] = [:]
        for intention in reviewed {
            for s in intention.suggestions {
                if s.selected { kept[s.kind, default: 0] += 1 } else { dropped[s.kind, default: 0] += 1 }
            }
        }
        for (kind, drops) in dropped {
            let total = drops + kept[kind, default: 0]
            guard drops >= Self.minimumDrops, Double(drops) / Double(total) >= Self.dropShare else { continue }
            upsert(key: Self.skipKey(kind), statement: Self.skipStatement(kind),
                   source: String(localized: "You unchecked it \(drops) of \(total) times"))
        }
        try? context.save()
    }

    /// "Remember that…" typed by the person.
    public func remember(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        context.insert(Memory(statement: trimmed, source: String(localized: "You told me")))
        try? context.save()
    }

    // MARK: Helpers

    static func skipKey(_ kind: String) -> String { "skip.\(kind)" }

    static func skipStatement(_ kind: String) -> String {
        switch kind {
        case "addToCalendar": String(localized: "You usually don’t want deadlines in your calendar.")
        case "addReminder": String(localized: "You usually don’t want reminders.")
        case "makePlan": String(localized: "You usually don’t want a plan of steps.")
        default: String(localized: "You usually skip this suggestion.")
        }
    }

    private func upsert(key: String, statement: String, source: String) {
        let existing = (try? context.fetch(FetchDescriptor<Memory>(predicate: #Predicate { $0.key == key })))?.first
        if let existing {
            // A memory the person switched off stays off; only the evidence line updates.
            existing.source = source
        } else {
            context.insert(Memory(statement: statement, source: source, key: key))
        }
    }
}


extension StudyBrief.Technique {
    public var displayName: String {
        switch self {
        case .summaries: String(localized: "summaries")
        case .flashcards: String(localized: "flashcards")
        case .practiceQuestions: String(localized: "practice questions")
        case .mindMaps: String(localized: "mind maps")
        case .explainOutLoud: String(localized: "explaining out loud")
        case .rereading: String(localized: "rereading")
        }
    }
}
