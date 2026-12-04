import Foundation
import SwiftData

/// Builds the one ModelContainer shared by the app, the share extension, widgets and intents.
public enum OrielStore {
    public static let appGroup = "group.app.oriel"
    public static let cloudKitContainer = "iCloud.app.oriel"

    public static let schema = Schema([
        GivenItem.self,
        Attachment.self,
        Intention.self,
        Step.self,
        ActionRecord.self,
        Memory.self
    ])

    public enum Mode: Sendable, Equatable {
        /// App: shared App Group store, synced to the user's private iCloud database.
        case app
        /// Extensions: same store and the same options as the app. Opening one store file with
        /// different CloudKit settings in two processes breaks persistent history, so the
        /// options must match; the system mirrors changes when the app next runs.
        case `extension`
        /// Tests and previews.
        case inMemory
    }

    public static func makeContainer(_ mode: Mode = .app) throws -> ModelContainer {
        if mode == .inMemory {
            let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: memory)
        }
        // App and extensions use identical options (see Mode.extension).
        // `.automatic` syncs to the iCloud container in the entitlements (iCloud.app.oriel)
        // and quietly stays local when there is none, as in a sideloaded test build.
        do {
            return try ModelContainer(for: schema, configurations: configuration(cloudKit: .automatic))
        } catch {
            // iCloud entitlement present but unusable: keep everything on the device
            // rather than falling back to memory and losing it.
            return try ModelContainer(for: schema, configurations: configuration(cloudKit: .none))
        }
    }

    /// The shared App Group store when the group is available; the app's own container
    /// otherwise (sideloaded builds may not get the group; the widget then shows nothing).
    static func configuration(cloudKit: ModelConfiguration.CloudKitDatabase) -> ModelConfiguration {
        let hasGroup = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) != nil
        return hasGroup
            ? ModelConfiguration(schema: schema, groupContainer: .identifier(appGroup), cloudKitDatabase: cloudKit)
            : ModelConfiguration(schema: schema, cloudKitDatabase: cloudKit)
    }

    /// "Forget everything": deletes every record. CloudKit propagates the deletes.
    @MainActor
    public static func forgetEverything(in context: ModelContext) throws {
        try context.delete(model: GivenItem.self)
        try context.delete(model: Attachment.self)
        try context.delete(model: Intention.self)
        try context.delete(model: Step.self)
        try context.delete(model: ActionRecord.self)
        try context.delete(model: Memory.self)
        try context.save()
    }
}
