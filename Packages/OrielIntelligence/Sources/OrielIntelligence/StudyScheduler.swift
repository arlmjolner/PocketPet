import Foundation

/// Puts plan steps on days and into free time. Plain Swift, no model: the model writes
/// the steps, this decides when (the on-device model is not for dates or arithmetic).
///
/// Rules:
/// - Only days from today to the day before the due date (14 days if there's no date).
/// - At most `minutesPerDay` of steps a day.
/// - Inside the study window (the learned time of day, otherwise 9:00–21:00),
///   never over a calendar event, never in the past, with 10 minutes' breathing room.
/// - Steps are spread evenly over the days, in order, so practice lands near the exam.
public enum StudyScheduler {
    public struct Item: Sendable, Equatable {
        public var minutes: Int
        public init(minutes: Int) { self.minutes = minutes }
    }

    public struct Window: Sendable, Equatable {
        public var startHour: Int
        public var endHour: Int
        public init(startHour: Int, endHour: Int) { self.startHour = startHour; self.endHour = endHour }
        public static let day = Window(startHour: 9, endHour: 21)
        public static let morning = Window(startHour: 8, endHour: 13)
        public static let afternoon = Window(startHour: 13, endHour: 18)
        public static let evening = Window(startHour: 18, endHour: 23)
    }

    /// One start time per item, nil when it doesn't fit before the due date.
    public static func schedule(_ items: [Item], now: Date, due: Date?, minutesPerDay: Int,
                                busy: [DateInterval], window: Window = .day,
                                calendar: Calendar = .current) -> [Date?] {
        guard !items.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now)
        let lastDay: Date = {
            if let due {
                let dueDay = calendar.startOfDay(for: due)
                return calendar.date(byAdding: .day, value: -1, to: dueDay) ?? dueDay
            }
            return calendar.date(byAdding: .day, value: 13, to: today) ?? today
        }()
        var days: [Date] = []
        var day = today
        while day <= lastDay, days.count < 60 {
            days.append(day)
            day = calendar.date(byAdding: .day, value: 1, to: day) ?? lastDay.addingTimeInterval(86_400)
        }
        if days.isEmpty { days = [today] }   // due tomorrow or today: everything goes today

        var used = [Int](repeating: 0, count: days.count)
        var taken: [DateInterval] = busy
        var result: [Date?] = []
        let gap: TimeInterval = 10 * 60

        for (index, item) in items.enumerated() {
            // Spread: item i starts looking on its share of the days.
            let target = min(days.count - 1, index * days.count / items.count)
            var placed: Date?
            for d in target..<days.count where used[d] + item.minutes <= max(minutesPerDay, item.minutes) {
                if let start = firstFreeSlot(on: days[d], minutes: item.minutes, after: now, taken: taken,
                                             window: window, gap: gap, calendar: calendar) {
                    placed = start
                    used[d] += item.minutes
                    taken.append(DateInterval(start: start, duration: TimeInterval(item.minutes * 60)))
                    break
                }
            }
            result.append(placed)
        }
        return result
    }

    static func firstFreeSlot(on day: Date, minutes: Int, after now: Date, taken: [DateInterval],
                              window: Window, gap: TimeInterval, calendar: Calendar) -> Date? {
        guard var cursor = calendar.date(bySettingHour: window.startHour, minute: 0, second: 0, of: day),
              let end = calendar.date(bySettingHour: min(window.endHour, 23), minute: window.endHour >= 24 ? 59 : 0, second: 0, of: day)
        else { return nil }
        if cursor < now {
            // Round up to the next quarter hour from now.
            let quarter = 15.0 * 60
            cursor = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / quarter).rounded(.up) * quarter)
        }
        let length = TimeInterval(minutes * 60)
        let blocks = taken.filter { $0.end > cursor && $0.start < end }.sorted { $0.start < $1.start }
        for block in blocks {
            if block.start.timeIntervalSince(cursor) >= length + gap { return cursor }
            cursor = max(cursor, block.end.addingTimeInterval(gap))
        }
        return end.timeIntervalSince(cursor) >= length ? cursor : nil
    }
}
