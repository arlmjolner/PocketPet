import AppIntents
import SwiftData
import WidgetKit
import OrielModel

/// Marks a step done. Used by the widget's Done button, so it runs without opening the app.
/// In the app and widget targets.
struct CompleteStepIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark Step Done"
    static let isDiscoverable = false

    @Parameter(title: "Step") var stepID: String

    init() {}
    init(stepID: UUID) { self.stepID = stepID.uuidString }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: stepID) else { return .result() }
        let context = SharedStore.container.mainContext
        let descriptor = FetchDescriptor<Step>(predicate: #Predicate { $0.id == id })
        if let step = try context.fetch(descriptor).first, step.doneAt == nil {
            step.doneAt = .now
            if let intention = step.intention, intention.progress >= 1 { intention.archived = true }
            try context.save()
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
