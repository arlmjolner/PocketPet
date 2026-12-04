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
