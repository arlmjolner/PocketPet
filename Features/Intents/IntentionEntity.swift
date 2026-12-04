import AppIntents
import CoreSpotlight
import SwiftData
import OrielModel

/// A saved thing, for Siri, Shortcuts and Spotlight (architecture spec, section 7).
struct IntentionEntity: AppEntity, IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Thing in Oriel"
    static let defaultQuery = IntentionQuery()

    let id: UUID
    let title: String
    let kind: String
    let due: Date?

    init(_ intention: Intention) {
        id = intention.id
        title = intention.title
        kind = intention.kind.rawValue
        due = intention.dueDate
    }

    var displayRepresentation: DisplayRepresentation {
        let subtitle = due.map { String(localized: "Due \($0.formatted(date: .abbreviated, time: .omitted))") } ?? ""
        return DisplayRepresentation(title: "\(title)", subtitle: "\(subtitle)", image: .init(systemName: symbol))
    }

    private var symbol: String {
        switch kind {
        case "assignment": "doc.text"
        case "event": "calendar"
        case "deadline": "flag"
        case "bill": "creditcard"
        case "idea": "lightbulb"
        default: "note.text"
        }
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let set = CSSearchableItemAttributeSet()
        set.displayName = title
        set.dueDate = due
        set.contentDescription = due.map { String(localized: "Due \($0.formatted(date: .abbreviated, time: .omitted))") }
        return set
    }
}

struct IntentionQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [IntentionEntity] {
        try fetch().filter { identifiers.contains($0.id) }.map(IntentionEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [IntentionEntity] {
        try fetch().filter { $0.title.localizedStandardContains(string) }.map(IntentionEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [IntentionEntity] {
        try fetch()
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
            .prefix(10).map(IntentionEntity.init)
    }

    @MainActor
    private func fetch() throws -> [Intention] {
        try SharedStore.container.mainContext.fetch(FetchDescriptor<Intention>(predicate: #Predicate { !$0.archived }))
    }
}

/// Keeps Spotlight in step with the store. Called when the app goes to the background.
enum SpotlightIndexer {
    @MainActor
    static func reindex(context: ModelContext) async {
        let all = (try? context.fetch(FetchDescriptor<Intention>(predicate: #Predicate { !$0.archived }))) ?? []
        let index = CSSearchableIndex.default()
        // Small stores: clearing and re-adding is simpler and safer than diffing.
        try? await index.deleteAppEntities(ofType: IntentionEntity.self)
        try? await index.indexAppEntities(all.map(IntentionEntity.init))
    }
}
