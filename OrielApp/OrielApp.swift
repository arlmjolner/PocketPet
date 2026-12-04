import SwiftUI
import SwiftData
import AppIntents
import Combine
import CoreData
import WidgetKit
import OrielModel
import OrielDesign
import OrielIntelligence

@main
struct OrielApp: App {
    @State private var ai = AIStatus()
    @State private var focus: FocusController
    @State private var router: AppRouter
    @State private var purchases = Purchases()

    init() {
        OrielFonts.register()
        let focus = FocusController()
        let router = AppRouter()
        _focus = State(initialValue: focus)
        _router = State(initialValue: router)
        // App Intents (Start Focus, Open Thing) reach the same objects the UI uses.
        AppDependencyManager.shared.add(dependency: focus)
        AppDependencyManager.shared.add(dependency: router)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(.orielInk)
                .environment(ai)
                .environment(focus)
                .environment(router)
                .environment(purchases)
        }
        .modelContainer(SharedStore.container)
    }
}

/// Where the app should be showing. Set by tabs, deep links and intents.
@Observable @MainActor
final class AppRouter {
    enum Tab: Hashable { case give, now, ask, find }
    var tab: Tab = .now
    /// Search text to put in Find (Spotlight and "Open Thing").
    var findQuery: String?

    func show(_ title: String) {
        findQuery = title
        tab = .find
    }
}

/// Four system tabs (UX spec section 2). Now is the default.
struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @Environment(AIStatus.self) private var ai
    @Environment(FocusController.self) private var focus
    @Environment(AppRouter.self) private var router
    @Environment(Purchases.self) private var purchases
    /// The fogged-window screen shows once per unavailable state, not on every launch.
    @AppStorage("noAISeenFor") private var noAISeenFor = ""
    @State private var showNoAI = false
    @AppStorage(OrielPrefs.Key.onboarded, store: OrielPrefs.suite) private var onboarded = false
    @AppStorage(OrielPrefs.Key.appearance, store: OrielPrefs.suite) private var appearance = "system"
    @AppStorage(OrielPrefs.Key.companionShape, store: OrielPrefs.suite) private var shapeRaw = CompanionShape.blob.rawValue

    /// The chosen companion, or the blob if it needs lifetime and lifetime isn't owned.
    private var shape: CompanionShape {
        let chosen = CompanionShape(rawValue: shapeRaw) ?? .blob
        return chosen.isFree || purchases.hasLifetime ? chosen : .blob
    }

    var body: some View {
        @Bindable var router = router
        @Bindable var focus = focus

        TabView(selection: $router.tab) {
            SwiftUI.Tab("Give", systemImage: "plus", value: AppRouter.Tab.give) {
                GiveView()
            }
            SwiftUI.Tab("Now", systemImage: "door.french.open", value: AppRouter.Tab.now) {
                NowView { router.tab = .give }
            }
            SwiftUI.Tab("Ask", systemImage: "bubble.left", value: AppRouter.Tab.ask) {
                AskView()
            }
            SwiftUI.Tab("Find", systemImage: "magnifyingglass", value: AppRouter.Tab.find) {
                FindView()
            }
        }
        .environment(\.companionShape, shape)
        .preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
        .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { _ in })) {
            OnboardingView {
                onboarded = true
                router.tab = .give
            }
            .environment(\.companionShape, shape)
        }
        .fullScreenCover(isPresented: $showNoAI) {
            NoAIView(status: ai) {
                noAISeenFor = "\(ai.state)"
                showNoAI = false
            }
        }
        .fullScreenCover(isPresented: $focus.isPresented) {
            FocusView()
        }
        .onOpenURL(perform: open)
        // Changes synced from another device: refresh the widget and Spotlight.
        .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange).debounce(for: .seconds(2), scheduler: RunLoop.main)) { _ in
            WidgetCenter.shared.reloadAllTimelines()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                ai.refresh()
                if ai.state.isAvailable {
                    noAISeenFor = ""
                    // Read whatever was given while away (share sheet, Siri, fogged window).
                    Task { await UnderstandingService(context: context).processQueue() }
                } else if onboarded && noAISeenFor != "\(ai.state)" && !focus.isPresented {
                    // Onboarding already explains a fogged window, so not on first launch.
                    showNoAI = true
                }
            case .background:
                WidgetCenter.shared.reloadAllTimelines()
                Task { await SpotlightIndexer.reindex(context: context) }
            default:
                break
            }
        }
    }

    /// oriel://now, oriel://give, oriel://focus (from the widget and the Live Activity).
    private func open(_ url: URL) {
        switch url.host() {
        case "give": router.tab = .give
        case "focus": if focus.session != nil { focus.isPresented = true } else { router.tab = .now }
        default: router.tab = .now
        }
    }
}
