import Foundation
import ActivityKit

/// Live Activity for Focus (architecture spec, section 7). In the app and widget targets.
struct FocusActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Set while running; the system counts down to it without updates from the app.
        var endDate: Date?
        /// Set while paused.
        var pausedRemaining: TimeInterval?
        /// Sky at the start, so the Lock Screen window matches the app.
        var sky: String
    }

    var stepTitle: String
    var intentionTitle: String
}
