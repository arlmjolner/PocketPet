import Foundation
import SwiftData
import OrielModel

/// One ModelContainer per process, shared by the app, its App Intents and the widget
/// extension (this file is in both targets). Two containers on one store in the same
/// process can miss each other's changes, so everything goes through this.
@MainActor
enum SharedStore {
    static let container: ModelContainer = {
        let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")
        do {
            return try OrielStore.makeContainer(isExtension ? .extension : .app)
        } catch {
            assertionFailure("Store failed: \(error)")
            return try! OrielStore.makeContainer(.inMemory)
        }
    }()
}
