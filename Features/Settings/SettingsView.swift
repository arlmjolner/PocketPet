import SwiftUI
import SwiftData
import EventKit
import AVFoundation
import UserNotifications
import WidgetKit
import OrielModel
import OrielDesign
import OrielIntelligence

/// Settings: permissions, language, appearance, the companion, Memory & brains,
/// lifetime, iCloud, and Forget everything. Opened from the gear on Now and Find.
struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AIStatus.self) private var ai
    @Environment(Purchases.self) private var purchases

    @AppStorage(OrielPrefs.Key.companionShape, store: OrielPrefs.suite) private var shapeRaw = CompanionShape.blob.rawValue
    @AppStorage(OrielPrefs.Key.companionName, store: OrielPrefs.suite) private var name = ""
    @AppStorage(OrielPrefs.Key.windowTheme, store: OrielPrefs.suite) private var windowTheme = "live"
    @AppStorage(OrielPrefs.Key.appearance, store: OrielPrefs.suite) private var appearance = "system"

    @State private var permissions = PermissionStatus()
    @State private var showUnlock = false
    @State private var confirmForget = false

    var body: some View {
        NavigationStack {
            List {
                permissionsSection
                languageSection
                appearanceSection
                companionSection
                Section {
                    NavigationLink {
                        MemoryAndBrainsView()
                    } label: {
                        Label("Memory & brains", systemImage: "brain")
                    }
                } footer: {
                    Text("How I think, and what I’ve learned about how you like things.")
                }
                lifetimeSection
                syncSection
                aboutSection
                Section {
                    Button("Forget everything", role: .destructive) { confirmForget = true }
                } footer: {
                    Text("Deletes everything you gave Oriel, every plan and memory, on this iPhone and in iCloud. Things already added to Calendar or Reminders stay there.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.orielWall)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showUnlock) { UnlockView() }
            .confirmationDialog("Forget everything?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Forget everything", role: .destructive, action: forget)
            } message: {
                Text("This can’t be undone.")
            }
            .task { await permissions.refresh() }
            // Coming back from the Settings app: show the new state.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await permissions.refresh(); ai.refresh() } }
            }
        }
    }

    // MARK: Permissions

    private var permissionsSection: some View {
        Section {
            permissionRow("calendar", "Calendar", permissions.calendar) {
                _ = try? await EKEventStore().requestFullAccessToEvents()
            }
            permissionRow("checklist", "Reminders", permissions.reminders) {
                _ = try? await EKEventStore().requestFullAccessToReminders()
            }
            permissionRow("bell", "Notifications", permissions.notifications) {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            }
            permissionRow("camera", "Camera", permissions.camera) {
                _ = await AVCaptureDevice.requestAccess(for: .video)
            }
            HStack {
                Label("Apple Intelligence", systemImage: "sparkles")
                Spacer()
                Text(ai.state.isAvailable ? String(localized: "On") : String(localized: "Off"))
                    .foregroundStyle(Color.orielInkSecondary)
            }
            .accessibilityElement(children: .combine)
        } header: {
            Text("Permissions")
        } footer: {
            Text("Oriel only asks when it needs something. To turn a permission off, use the Settings app.")
        }
    }

    private func permissionRow(_ symbol: String, _ title: LocalizedStringKey, _ state: PermissionStatus.State,
                               request: @escaping () async -> Void) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            switch state {
            case .notAsked:
                Button("Allow") { Task { await request(); await permissions.refresh() } }
                    .buttonStyle(.bordered).tint(Color.orielInk)
            case .allowed:
                Text("Allowed").foregroundStyle(Color.orielInkSecondary)
            case .limited:
                Button("Limited") { openAppSettings() }.foregroundStyle(Color.orielInkSecondary)
            case .off:
                Button("Turn on in Settings") { openAppSettings() }
                    .font(.orielCaption).foregroundStyle(Color.orielInk)
            }
        }
    }

    // MARK: Language and appearance

    private var languageSection: some View {
        Section {
            Button { openAppSettings() } label: {
                HStack {
                    Label("Language", systemImage: "globe").foregroundStyle(Color.orielInk)
                    Spacer()
                    Text(currentLanguage).foregroundStyle(Color.orielInkSecondary)
                    Image(systemName: "arrow.up.forward.app").foregroundStyle(Color.orielInkSecondary)
                }
            }
        } footer: {
            Text("Oriel speaks English and Spanish. iPhone sets each app’s language in the Settings app, under Oriel → Language.")
        }
    }

    private var currentLanguage: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale.current.localizedString(forLanguageCode: code)?.capitalized ?? code
    }

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Appearance", selection: $appearance) {
                Text("Match iPhone").tag("system")
                Text("Light (white wall)").tag("light")
                Text("Dark").tag("dark")
            }
        }
    }

    // MARK: Companion

    private var companionSection: some View {
        Section("Your companion") {
            CompanionPicker(selection: $shapeRaw, hasLifetime: purchases.hasLifetime) { showUnlock = true }
                .onChange(of: shapeRaw) { WidgetCenter.shared.reloadAllTimelines() }
                .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
            TextField("Name", text: $name)
            Picker("Window in widgets", selection: Binding(
                get: { purchases.hasLifetime ? windowTheme : "live" },
                set: { value in
                    if value != "live" && !purchases.hasLifetime { showUnlock = true; return }
                    windowTheme = value
                    WidgetCenter.shared.reloadAllTimelines()
                })) {
                Text("Follows the time of day").tag("live")
                Text("Morning").tag(SkyState.morning.rawValue)
                Text("Afternoon").tag(SkyState.afternoon.rawValue)
                Text("Dusk").tag(SkyState.dusk.rawValue)
                Text("Night").tag(SkyState.night.rawValue)
            }
        }
    }

    // MARK: Lifetime, sync, about

    private var lifetimeSection: some View {
        Section {
            if purchases.hasLifetime {
                Label("Lifetime unlocked. Thank you.", systemImage: "checkmark.seal")
            } else {
                Button("Keep Oriel for life") { showUnlock = true }
                Button("Restore purchase") { Task { await purchases.restore() } }
            }
        } footer: {
            if let message = purchases.message { Text(message) }
        }
    }

    private var syncSection: some View {
        Section {
            if FileManager.default.ubiquityIdentityToken != nil {
                Label("Synced with your iCloud account", systemImage: "icloud")
            } else {
                Label("iCloud is off. Everything stays on this iPhone.", systemImage: "icloud.slash")
            }
        } footer: {
            Text("Oriel uses your private iCloud database. Nobody else, Oriel included, can read it.")
        }
    }

    private var aboutSection: some View {
        Section("About") {
            HStack {
                Text("Version")
                Spacer()
                Text(appVersion).foregroundStyle(Color.orielInkSecondary)
            }
            Text("What you give Oriel is read on this iPhone. It isn’t uploaded or used to train anything.")
                .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
        }
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "1.0") (\(info?["CFBundleVersion"] as? String ?? "1"))"
    }

    // MARK: Actions

    private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    private func forget() {
        try? OrielStore.forgetEverything(in: context)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await SpotlightIndexer.reindex(context: context) }
        dismiss()
    }
}

/// Current permission states, read without asking.
@Observable @MainActor
final class PermissionStatus {
    enum State { case notAsked, allowed, limited, off }

    var calendar: State = .notAsked
    var reminders: State = .notAsked
    var notifications: State = .notAsked
    var camera: State = .notAsked

    func refresh() async {
        calendar = Self.map(EKEventStore.authorizationStatus(for: .event))
        reminders = Self.map(EKEventStore.authorizationStatus(for: .reminder))
        camera = switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: .notAsked
        case .authorized: .allowed
        default: .off
        }
        notifications = switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notAsked
        case .authorized, .ephemeral: .allowed
        case .provisional: .limited
        default: .off
        }
    }

    private static func map(_ status: EKAuthorizationStatus) -> State {
        switch status {
        case .notDetermined: .notAsked
        case .fullAccess: .allowed
        case .writeOnly: .limited
        default: .off
        }
    }
}
