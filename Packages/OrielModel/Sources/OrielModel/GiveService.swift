import Foundation
import SwiftData

/// Saving what the user gives. Always instant, always works without AI.
@MainActor
public struct GiveService {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    public struct Draft: Sendable {
        public var text: String
        public var source: GivenSource
        public var attachments: [(kind: AttachmentKind, fileName: String, data: Data)]

        public init(text: String = "", source: GivenSource = .typed,
                    attachments: [(kind: AttachmentKind, fileName: String, data: Data)] = []) {
            self.text = text
            self.source = source
            self.attachments = attachments
        }

        /// The Give button is enabled only when there is something to give.
        public var canGive: Bool {
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty
        }
    }

    public enum GiveError: Error, Equatable {
        case empty
    }

    /// Saves a GivenItem with status `.queued`. Understanding happens later (milestone 2).
    @discardableResult
    public func give(_ draft: Draft) throws -> GivenItem {
        guard draft.canGive else { throw GiveError.empty }
        let item = GivenItem(
            text: draft.text.trimmingCharacters(in: .whitespacesAndNewlines),
            source: draft.source
        )
        context.insert(item)
        for file in draft.attachments {
            let attachment = Attachment(kind: file.kind, fileName: file.fileName, data: file.data)
            attachment.item = item
            context.insert(attachment)
        }
        try context.save()
        return item
    }
}
