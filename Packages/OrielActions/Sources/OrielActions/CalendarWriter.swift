import Foundation
import EventKit
import OrielModel

/// The only door to Calendar and Reminders. A protocol so tests never touch the real stores.
public protocol CalendarWriter: Sendable {
    /// Asks once, at the moment of the first write of that kind (UX spec: permissions in context).
    func requestAccess(for kind: ActionKind) async throws -> Bool
    func addEvent(title: String, start: Date, allDay: Bool, notes: String?, minutes: Int) async throws -> String
    func addReminder(title: String, due: Date?, notes: String?) async throws -> String
    /// Removing something the person already deleted is not an error.
    func remove(_ kind: ActionKind, identifier: String) async throws
}

public enum CalendarWriteError: Error, Equatable {
    case accessDenied(ActionKind)
    case noDefaultList
}

/// EventKit implementation. Full access is needed (not write-only) because undo has to
/// find the event again, and write-only access can't read events back.
public final class EventKitWriter: CalendarWriter, @unchecked Sendable {
    private let store = EKEventStore()

    public init() {}

    public func requestAccess(for kind: ActionKind) async throws -> Bool {
        switch kind {
        case .calendarEvent: try await store.requestFullAccessToEvents()
        case .reminder: try await store.requestFullAccessToReminders()
        case .plan: true
        }
    }

    public func addEvent(title: String, start: Date, allDay: Bool, notes: String?, minutes: Int) async throws -> String {
        guard let calendar = store.defaultCalendarForNewEvents else { throw CalendarWriteError.noDefaultList }
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = title
        event.isAllDay = allDay
        event.startDate = start
        event.endDate = allDay ? start : start.addingTimeInterval(TimeInterval(minutes * 60))
        event.notes = notes
        try store.save(event, span: .thisEvent, commit: true)
        return event.eventIdentifier ?? event.calendarItemIdentifier
    }

    public func addReminder(title: String, due: Date?, notes: String?) async throws -> String {
        guard let list = store.defaultCalendarForNewReminders() else { throw CalendarWriteError.noDefaultList }
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        reminder.title = title
        reminder.notes = notes
        if let due {
            reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
            reminder.addAlarm(EKAlarm(absoluteDate: due))
        }
        try store.save(reminder, commit: true)
        return reminder.calendarItemIdentifier
    }

    public func remove(_ kind: ActionKind, identifier: String) async throws {
        switch kind {
        case .calendarEvent:
            guard let event = store.event(withIdentifier: identifier) else { return }
            try store.remove(event, span: .thisEvent, commit: true)
        case .reminder:
            guard let reminder = store.calendarItem(withIdentifier: identifier) as? EKReminder else { return }
            try store.remove(reminder, commit: true)
        case .plan:
            return
        }
    }
}

// MARK: - Reading busy time

/// Busy time from the person's calendars, so study sessions go into free time.
public protocol CalendarReader: Sendable {
    func busyIntervals(from start: Date, to end: Date) async -> [DateInterval]
}

public final class EventKitReader: CalendarReader, @unchecked Sendable {
    private let store = EKEventStore()

    public init() {}

    /// Asks for Calendar access if it hasn't been asked yet. Empty when not allowed.
    public func busyIntervals(from start: Date, to end: Date) async -> [DateInterval] {
        if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            _ = try? await store.requestFullAccessToEvents()
        }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.availability != .free && $0.notes?.contains("Added by Oriel") != true }
            .map { DateInterval(start: $0.startDate, end: max($0.startDate, $0.endDate)) }
    }
}
