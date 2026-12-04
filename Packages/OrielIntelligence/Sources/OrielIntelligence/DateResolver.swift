import Foundation

/// Dates are checked in Swift, never trusted blindly from the model
/// (the on-device model is not for maths or facts).
public enum DateResolver {
    public struct Result: Equatable, Sendable {
        public var date: Date?
        /// A stated date that has already passed gets a "Check" tag.
        public var isPast: Bool
    }

    /// Parses "YYYY-MM-DD" and optional "HH:MM". A date with no time means end of that day.
    public static func resolve(date: String, time: String, today: Date,
                               calendar: Calendar = .current) -> Result {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              (1...12).contains(parts[1]), (1...31).contains(parts[2]) else {
            return Result(date: nil, isPast: false)
        }
        var components = DateComponents(year: parts[0], month: parts[1], day: parts[2])
        let clock = time.split(separator: ":").compactMap { Int($0) }
        if clock.count == 2, (0...23).contains(clock[0]), (0...59).contains(clock[1]) {
            components.hour = clock[0]
            components.minute = clock[1]
        } else {
            components.hour = 23
            components.minute = 59
        }
        guard let resolved = calendar.date(from: components),
              calendar.component(.day, from: resolved) == parts[2] else {
            // e.g. 31 February: the model invented an impossible date.
            return Result(date: nil, isPast: false)
        }
        return Result(date: resolved, isPast: resolved < today)
    }
}
