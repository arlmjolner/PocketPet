import Foundation
import SwiftData
import OrielModel
import OrielIntelligence

/// Exactly what one approved action will write. Confirm shows these, word for word.
public struct ActionDraft: Identifiable, Equatable, Sendable {
    public let id: String
    public let kind: ActionKind
    /// Where it goes: "Calendar", "Reminders", "Oriel".
    public let destination: String
    public let title: String
    public let date: Date?
    public let allDay: Bool
    /// Nil when the action can be done; otherwise why not ("Needs a date first").
    public let blocker: String?
}

/// Result of Confirm: what was written (each with undo) and what failed.
public struct ActionOutcome {
    public var done: [ActionRecord] = []
    public var failed: [(draft: ActionDraft, message: String)] = []
}

/// Turns the suggestions kept on Understand into real writes, each recorded for undo
/// (architecture spec, section 7). Nothing is written without Confirm.
@MainActor
public final class ActionService {
    private let context: ModelContext
    private let writer: CalendarWriter
    private let plans: PlanService

    public init(context: ModelContext, writer: CalendarWriter = EventKitWriter(), plans: PlanService? = nil) {
        self.context = context
        self.writer = writer
        self.plans = plans ?? PlanService(context: context)
    }

    // MARK: Drafts

    public static func drafts(for intention: Intention) -> [ActionDraft] {
        intention.suggestions.filter(\.selected).compactMap { draft(for: $0, intention: intention) }
    }

    static func draft(for suggestion: SuggestedActionRecord, intention: Intention) -> ActionDraft? {
        let due = intention.dueDate
        let dateOnly = due.map(isDateOnly) ?? false
        switch suggestion.kind {
        case "addToCalendar":
            let title = intention.kind == .event ? intention.title : String(localized: "Due: \(intention.title)")
            return ActionDraft(id: suggestion.id, kind: .calendarEvent, destination: String(localized: "Calendar"),
                               title: title, date: due, allDay: dateOnly || intention.kind != .event,
                               blocker: due == nil ? String(localized: "Needs a date first") : nil)
        case "addReminder":
            return ActionDraft(id: suggestion.id, kind: .reminder, destination: String(localized: "Reminders"),
                               title: intention.title, date: due, allDay: dateOnly, blocker: nil)
        case "makePlan":
            return ActionDraft(id: suggestion.id, kind: .plan, destination: "Oriel",
                               title: String(localized: "A plan of small steps"), date: nil, allDay: false, blocker: nil)
        default:
            return nil
        }
    }

    /// DateResolver stores "date, no time" as 23:59.
    static func isDateOnly(_ date: Date) -> Bool {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return c.hour == 23 && c.minute == 59
    }

    // MARK: Perform

    public func perform(_ drafts: [ActionDraft], for intention: Intention) async -> ActionOutcome {
        var outcome = ActionOutcome()
        let notes = String(localized: "Added by Oriel")

        for draft in drafts where draft.blocker == nil {
            do {
                let identifier: String?
                switch draft.kind {
                case .calendarEvent:
                    guard try await writer.requestAccess(for: .calendarEvent) else { throw CalendarWriteError.accessDenied(.calendarEvent) }
                    let start = draft.allDay ? Calendar.current.startOfDay(for: draft.date!) : draft.date!
                    identifier = try await writer.addEvent(title: draft.title, start: start, allDay: draft.allDay, notes: notes, minutes: 60)
                case .reminder:
                    guard try await writer.requestAccess(for: .reminder) else { throw CalendarWriteError.accessDenied(.reminder) }
                    identifier = try await writer.addReminder(title: draft.title, due: draft.date, notes: notes)
                case .plan:
                    await plans.makePlan(for: intention)
                    identifier = nil
                }
                let record = ActionRecord(kind: draft.kind, externalIdentifier: identifier)
                context.insert(record)
                record.intention = intention
                outcome.done.append(record)
            } catch CalendarWriteError.accessDenied(let kind) {
                outcome.failed.append((draft, kind == .reminder
                    ? String(localized: "Oriel can’t add to Reminders. You can allow it in Settings.")
                    : String(localized: "Oriel can’t add to Calendar. You can allow it in Settings.")))
            } catch {
                outcome.failed.append((draft, String(localized: "Couldn’t add this. Please try again.")))
            }
        }
        try? context.save()
        return outcome
    }

    // MARK: Study sessions

    /// Puts each scheduled, unfinished step in the calendar as a study block, each one
    /// recorded for undo. Returns how many were added.
    @discardableResult
    public func addStudySessions(for intention: Intention) async -> Int {
        guard (try? await writer.requestAccess(for: .calendarEvent)) == true else { return 0 }
        let steps = (intention.steps ?? []).filter { $0.doneAt == nil && $0.scheduledFor != nil }
        var added = 0
        for step in steps {
            guard let start = step.scheduledFor else { continue }
            let title = String(localized: "Study: \(step.title)")
            if let id = try? await writer.addEvent(title: title, start: start, allDay: false,
                                                   notes: String(localized: "Added by Oriel") + "\n" + intention.title,
                                                   minutes: step.minutes) {
                let record = ActionRecord(kind: .calendarEvent, externalIdentifier: id)
                context.insert(record)
                record.intention = intention
                added += 1
            }
        }
        try? context.save()
        return added
    }

    // MARK: Undo

    public func undo(_ record: ActionRecord) async throws {
        guard !record.undone else { return }
        switch record.kind {
        case .calendarEvent, .reminder:
            if let id = record.externalIdentifier { try await writer.remove(record.kind, identifier: id) }
        case .plan:
            if let intention = record.intention { plans.removePlan(from: intention) }
        }
        record.undone = true
        try? context.save()
    }
}
