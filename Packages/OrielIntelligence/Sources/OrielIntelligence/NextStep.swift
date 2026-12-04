import Foundation
import OrielModel

/// What Now shows: one step, and why it's this one (architecture spec, section 6).
public struct NextStep: Identifiable {
    public var id: UUID { step?.id ?? intention.id }
    public let intention: Intention
    /// Nil when the intention has no plan yet (Now offers "Make a plan" or "Mark done").
    public let step: Step?
    public let reason: String
}

/// Picks the next step. Plain rules, no model: predictable, testable, instant.
/// 1. Leave out archived items, events without a plan or already past, finished plans
///    and steps skipped until later. (An exam with a study plan counts: seen on device,
///    Now was empty while "Examen antropologia" had three steps.)
/// 2. Rank by due date: overdue first, then soonest. Undated items come last, oldest first.
/// 3. Inside an intention, the first undone step in order.
public enum NextStepEngine {
    public static func ranked(_ intentions: [Intention], now: Date = .now, calendar: Calendar = .current) -> [NextStep] {
        intentions
            .filter { !$0.archived }
            .compactMap { candidate(for: $0, now: now, calendar: calendar) }
            .sorted { a, b in
                // A step planned for today (or an earlier day) comes before one planned later.
                let aNow = plannedByToday(a.step, now: now, calendar: calendar)
                let bNow = plannedByToday(b.step, now: now, calendar: calendar)
                if aNow != bNow { return aNow }
                return switch (a.intention.dueDate, b.intention.dueDate) {
                case let (x?, y?): x < y
                case (.some, nil): true
                case (nil, .some): false
                case (nil, nil): a.intention.createdAt < b.intention.createdAt
                }
            }
    }

    public static func next(_ intentions: [Intention], now: Date = .now) -> NextStep? {
        ranked(intentions, now: now).first
    }

    /// Events and dated items in the next `days` days, for the "Coming up" list.
    public static func comingUp(_ intentions: [Intention], now: Date = .now, days: Int = 14, calendar: Calendar = .current) -> [Intention] {
        let end = calendar.date(byAdding: .day, value: days, to: now) ?? now
        return intentions
            .filter { !$0.archived }
            .filter { guard let d = $0.dueDate else { return false }; return d >= now && d <= end }
            .sorted { ($0.dueDate ?? now) < ($1.dueDate ?? now) }
    }

    static func candidate(for intention: Intention, now: Date, calendar: Calendar) -> NextStep? {
        let steps = (intention.steps ?? []).sorted { $0.order < $1.order }
        let reason = reason(for: intention.dueDate, now: now, calendar: calendar)

        if intention.kind == .event {
            guard !steps.isEmpty else { return nil }
            if let due = intention.dueDate, due < calendar.startOfDay(for: now) { return nil }
        }

        if steps.isEmpty {
            // Ideas and notes without a plan don't compete for Now.
            guard [.assignment, .deadline, .bill].contains(intention.kind) else { return nil }
            return NextStep(intention: intention, step: nil, reason: reason)
        }
        guard steps.contains(where: { $0.doneAt == nil }) else { return nil }
        let available = steps.first { $0.doneAt == nil && ($0.skippedUntil ?? .distantPast) <= now }
        guard let available else { return nil }
        if let planned = available.scheduledFor, calendar.startOfDay(for: planned) > calendar.startOfDay(for: now) {
            let day = planned.formatted(.dateTime.weekday(.wide))
            return NextStep(intention: intention, step: available,
                            reason: String(localized: "Planned for \(day). \(reason)"))
        }
        return NextStep(intention: intention, step: available, reason: reason)
    }

    static func plannedByToday(_ step: Step?, now: Date, calendar: Calendar) -> Bool {
        guard let planned = step?.scheduledFor else { return false }
        return calendar.startOfDay(for: planned) <= calendar.startOfDay(for: now)
    }

    public static func reason(for due: Date?, now: Date, calendar: Calendar) -> String {
        guard let due else { return String(localized: "No date. Whenever you’re ready.") }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day ?? 0
        return switch days {
        case ..<0: String(localized: "Overdue")
        case 0: String(localized: "Due today")
        case 1: String(localized: "Due tomorrow")
        default: String(localized: "Due in \(days) days")
        }
    }
}
