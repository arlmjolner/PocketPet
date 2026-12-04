import Foundation

/// The Focus timer as plain values (UX spec 3.3). Based on an end date, not a ticking
/// counter, so it stays right when the app is suspended and matches the Live Activity.
public struct FocusClock: Equatable, Codable, Sendable {
    /// Total planned length, including any extensions.
    public private(set) var duration: TimeInterval
    /// When the timer ends, while running.
    public private(set) var endDate: Date?
    /// Time left, while paused.
    public private(set) var pausedRemaining: TimeInterval?

    public init(minutes: Int, start: Date) {
        duration = TimeInterval(max(minutes, 1) * 60)
        endDate = start.addingTimeInterval(duration)
    }

    public var isPaused: Bool { pausedRemaining != nil }

    public func remaining(at now: Date) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        guard let endDate else { return 0 }
        return max(0, endDate.timeIntervalSince(now))
    }

    public func isFinished(at now: Date) -> Bool { !isPaused && remaining(at: now) <= 0 }

    /// 0 at the start, 1 when time is up.
    public func progress(at now: Date) -> Double {
        guard duration > 0 else { return 1 }
        return min(1, max(0, 1 - remaining(at: now) / duration))
    }

    public mutating func pause(at now: Date) {
        guard !isPaused else { return }
        pausedRemaining = remaining(at: now)
        endDate = nil
    }

    public mutating func resume(at now: Date) {
        guard let pausedRemaining else { return }
        endDate = now.addingTimeInterval(pausedRemaining)
        self.pausedRemaining = nil
    }

    /// "Keep going": adds minutes, counting from now if time was already up.
    public mutating func extend(minutes: Int, at now: Date) {
        let extra = TimeInterval(minutes * 60)
        if let pausedRemaining {
            self.pausedRemaining = pausedRemaining + extra
        } else {
            let base = max(endDate ?? now, now)
            endDate = base.addingTimeInterval(extra)
        }
        duration += extra
    }
}
