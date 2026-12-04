import Foundation
import Observation
import ActivityKit
import UserNotifications
import SwiftData
import WidgetKit
import OrielModel
import OrielDesign
import OrielIntelligence

/// Runs one Focus session: the clock, the Live Activity and the end notification.
/// One per app; Now, the Start intent and deep links all use it.
@Observable @MainActor
final class FocusController {
    struct Session: Equatable {
        let stepID: UUID
        let stepTitle: String
        let intentionTitle: String
        var clock: FocusClock
    }

    private(set) var session: Session?
    /// True when time is up and the "Did you finish?" choice is showing.
    private(set) var timeIsUp = false
    var isPresented = false

    private var activity: Activity<FocusActivityAttributes>?
    private var endWatcher: Task<Void, Never>?
    private static let notificationID = "oriel.focus.end"

    // MARK: Start and stop

    func start(_ step: Step, minutes: Int? = nil) async {
        await stop()
        let clock = FocusClock(minutes: minutes ?? step.minutes, start: .now)
        session = Session(stepID: step.id, stepTitle: step.title,
                          intentionTitle: step.intention?.title ?? "", clock: clock)
        timeIsUp = false
        isPresented = true
        await askForNotificationsIfNeeded()
        scheduleEnd()
        startActivity()
    }

    func pause() {
        guard var s = session else { return }
        s.clock.pause(at: .now)
        session = s
        endWatcher?.cancel()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        updateActivity()
    }

    func resume() {
        guard var s = session else { return }
        s.clock.resume(at: .now)
        session = s
        scheduleEnd()
        updateActivity()
    }

    func keepGoing(minutes: Int = 10) {
        guard var s = session else { return }
        s.clock.extend(minutes: minutes, at: .now)
        session = s
        timeIsUp = false
        scheduleEnd()
        updateActivity()
    }

    /// Ends the session. `stepDone` marks the step done in the store.
    func finish(stepDone: Bool, context: ModelContext) async {
        if let session {
            let id = session.stepID
            let descriptor = FetchDescriptor<Step>(predicate: #Predicate { $0.id == id })
            if let step = try? context.fetch(descriptor).first {
                // Minutes actually focused teach Oriel how long your sessions really are.
                let spent = Int((session.clock.duration - session.clock.remaining(at: .now)) / 60)
                step.focusedMinutes += max(0, spent)
                if stepDone {
                    step.doneAt = .now
                    if let intention = step.intention, intention.progress >= 1 { intention.archived = true }
                }
                try? context.save()
                MemoryService(context: context).learnStudyHabits()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        await stop()
        isPresented = false
    }

    func stop() async {
        endWatcher?.cancel()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        if let activity {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        activity = nil
        session = nil
        timeIsUp = false
    }

    // MARK: End of time

    private func scheduleEnd() {
        endWatcher?.cancel()
        guard let session, let end = session.clock.endDate else { return }
        endWatcher = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            self?.timeIsUp = true
            self?.updateActivity()
        }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Time’s up")
        content.body = String(localized: "\(session.stepTitle). Did you finish?")
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
    }

    /// Asked the first time Focus starts, when the reason is obvious.
    private func askForNotificationsIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    // MARK: Live Activity

    private var state: FocusActivityAttributes.ContentState? {
        guard let session else { return nil }
        return .init(endDate: session.clock.endDate, pausedRemaining: session.clock.pausedRemaining,
                     sky: OrielPrefs.widgetSky(at: .now).rawValue)
    }

    private func startActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, let session, let state else { return }
        let attributes = FocusActivityAttributes(stepTitle: session.stepTitle, intentionTitle: session.intentionTitle)
        activity = try? Activity.request(
            attributes: attributes,
            content: .init(state: state, staleDate: session.clock.endDate),
            pushType: nil
        )
    }

    private func updateActivity() {
        guard let activity, let state else { return }
        Task { await activity.update(.init(state: state, staleDate: state.endDate)) }
    }
}
