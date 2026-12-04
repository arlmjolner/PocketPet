import AppIntents
import SwiftData
import WidgetKit
import OrielModel
import OrielIntelligence

// MARK: - Give

/// "Give Oriel something": saves the text, read later like anything else given.
struct GiveIntent: AppIntent {
    static let title: LocalizedStringResource = "Give Oriel Something"
    static let description = IntentDescription("Saves a note, task or date for Oriel to read and plan.")

    @Parameter(title: "What", requestValueDialog: "What should I keep?")
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try GiveService(context: SharedStore.container.mainContext).give(.init(text: text, source: .intent))
        try SharedStore.container.mainContext.save()
        return .result(dialog: "Got it. I’ll read it next time you open Oriel.")
    }
}

// MARK: - What's next

struct NextStepIntent: AppIntent {
    static let title: LocalizedStringResource = "What’s My Next Step"
    static let description = IntentDescription("Tells you the one next step Oriel suggests.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let context = SharedStore.container.mainContext
        let all = try context.fetch(FetchDescriptor<Intention>(predicate: #Predicate { !$0.archived }))
        guard let next = NextStepEngine.next(all) else {
            return .result(value: "", dialog: "Nothing’s waiting. Enjoy it.")
        }
        let title = next.step?.title ?? next.intention.title
        return .result(value: title, dialog: "\(title). \(next.reason).")
    }
}

// MARK: - Start focus

/// Opens Oriel and starts Focus on the next step.
struct StartFocusIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Focus"
    static let description = IntentDescription("Starts a Focus timer on your next step.")
    static let openAppWhenRun = true

    @Dependency private var focus: FocusController

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = SharedStore.container.mainContext
        let all = try context.fetch(FetchDescriptor<Intention>(predicate: #Predicate { !$0.archived }))
        guard let step = NextStepEngine.next(all)?.step else {
            return .result(dialog: "There’s no step to focus on yet. Make a plan in Oriel first.")
        }
        await focus.start(step)
        return .result(dialog: "Focusing on \(step.title).")
    }
}

// MARK: - Open a thing (Spotlight, Shortcuts)

struct OpenIntentionIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Thing"

    @Parameter(title: "Thing") var target: IntentionEntity
    @Dependency private var router: AppRouter

    @MainActor
    func perform() async throws -> some IntentResult {
        router.show(target.title)
        return .result()
    }
}

// MARK: - Siri and Shortcuts phrases

struct OrielShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: GiveIntent(),
                    phrases: ["Give \(.applicationName) something", "Tell \(.applicationName) something"],
                    shortTitle: "Give", systemImageName: "plus")
        AppShortcut(intent: NextStepIntent(),
                    phrases: ["What’s next in \(.applicationName)", "What’s my next step in \(.applicationName)"],
                    shortTitle: "Next step", systemImageName: "door.french.open")
        AppShortcut(intent: StartFocusIntent(),
                    phrases: ["Start focus in \(.applicationName)", "Focus with \(.applicationName)"],
                    shortTitle: "Focus", systemImageName: "timer")
    }
}
