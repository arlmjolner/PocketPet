import Foundation
import SwiftData

// CloudKit sync rules (SwiftData + private database):
// - every stored property has a default value or is optional
// - every relationship is optional
// - no @Attribute(.unique)
// Enums are stored as raw String values so the CloudKit schema stays simple.

// MARK: - Enums

public enum GivenSource: String, Codable, CaseIterable, Sendable {
    case typed, share, photo, scan, file, paste, intent
}

public enum GivenStatus: String, Codable, Sendable {
    /// Saved, waiting for the on-device model.
    case queued
    /// The model is reading it now.
    case understanding
    /// Turned into an Intention.
    case understood
    /// Kept as a plain note (model refused, unsupported, or user chose "Just save it").
    case note
    /// Could not be read; kept so nothing is lost.
    case failed
}

public enum IntentionKind: String, Codable, CaseIterable, Sendable {
    case assignment, event, deadline, bill, idea, note
}

public enum AttachmentKind: String, Codable, Sendable {
    case image, pdf, other
}

public enum ActionKind: String, Codable, Sendable {
    case calendarEvent, reminder, plan
}

// MARK: - Models

/// Everything the user gives Oriel. The raw input is always kept.
@Model
public final class GivenItem {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var text: String = ""
    public var sourceRaw: String = GivenSource.typed.rawValue
    public var statusRaw: String = GivenStatus.queued.rawValue

    @Relationship(deleteRule: .cascade, inverse: \Attachment.item)
    public var attachments: [Attachment]? = []

    @Relationship(deleteRule: .nullify, inverse: \Intention.givenItem)
    public var intention: Intention?

    public init(text: String, source: GivenSource) {
        self.text = text
        self.sourceRaw = source.rawValue
    }

    public var source: GivenSource {
        get { GivenSource(rawValue: sourceRaw) ?? .typed }
        set { sourceRaw = newValue.rawValue }
    }

    public var status: GivenStatus {
        get { GivenStatus(rawValue: statusRaw) ?? .queued }
        set { statusRaw = newValue.rawValue }
    }
}

/// Images and PDFs attached to a given item. Large data lives outside the database file.
@Model
public final class Attachment {
    public var id: UUID = UUID()
    public var kindRaw: String = AttachmentKind.other.rawValue
    public var fileName: String = ""
    @Attribute(.externalStorage) public var data: Data?
    /// Text pulled out by PDFKit or OCR, cached for search.
    public var extractedText: String?
    public var item: GivenItem?

    public init(kind: AttachmentKind, fileName: String, data: Data?) {
        self.kindRaw = kind.rawValue
        self.fileName = fileName
        self.data = data
    }

    public var kind: AttachmentKind {
        get { AttachmentKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }
}

/// The understood thing: what Find lists and plans are built from.
@Model
public final class Intention {
    public var id: UUID = UUID()
    public var createdAt: Date = Date.now
    public var updatedAt: Date = Date.now
    public var kindRaw: String = IntentionKind.note.rawValue
    public var title: String = ""
    public var dueDate: Date?
    /// Extra fields (length, amount, sources…) as JSON, so new item types need no migration.
    public var fieldsJSON: Data?
    public var archived: Bool = false
    /// Actions the model suggested, as JSON ([SuggestedActionRecord]); shown on Understand and Confirm.
    public var suggestionsJSON: Data?
    /// Field names the model was unsure about; shown with a "Check" tag.
    public var unsureFieldsJSON: Data?
    /// Answers from plan setup (exam format, topics, material text, time per day…), as JSON.
    public var briefJSON: Data?

    public var givenItem: GivenItem?

    @Relationship(deleteRule: .cascade, inverse: \Step.intention)
    public var steps: [Step]? = []

    @Relationship(deleteRule: .cascade, inverse: \ActionRecord.intention)
    public var actions: [ActionRecord]? = []

    public init(kind: IntentionKind, title: String, dueDate: Date? = nil) {
        self.kindRaw = kind.rawValue
        self.title = title
        self.dueDate = dueDate
    }

    public var kind: IntentionKind {
        get { IntentionKind(rawValue: kindRaw) ?? .note }
        set { kindRaw = newValue.rawValue }
    }

    /// Share of steps done, 0...1. Drives the progress window in Find.
    public var progress: Double {
        let all = steps ?? []
        guard !all.isEmpty else { return 0 }
        return Double(all.filter { $0.doneAt != nil }.count) / Double(all.count)
    }

    public var fields: [String: String] {
        get {
            guard let fieldsJSON else { return [:] }
            return (try? JSONDecoder().decode([String: String].self, from: fieldsJSON)) ?? [:]
        }
        set { fieldsJSON = try? JSONEncoder().encode(newValue) }
    }
}

/// One small step of a plan. What Now suggests.
@Model
public final class Step {
    public var id: UUID = UUID()
    public var title: String = ""
    public var minutes: Int = 15
    public var order: Int = 0
    public var doneAt: Date?
    public var skippedUntil: Date?
    /// When the plan put this step (a day and a start time inside a free slot).
    public var scheduledFor: Date?
    /// "learn", "review" or "practice": keeps practice near the exam.
    public var phaseRaw: String = ""
    /// Minutes actually spent in Focus on this step; teaches typical session length.
    public var focusedMinutes: Int = 0
    /// Times "Not now" was tapped; teaches which kinds of step get put off.
    public var skipCount: Int = 0
    public var intention: Intention?

    public init(title: String, minutes: Int, order: Int) {
        self.title = title
        self.minutes = minutes
        self.order = order
    }
}

/// Every approved write outside Oriel, kept for undo.
@Model
public final class ActionRecord {
    public var id: UUID = UUID()
    public var kindRaw: String = ActionKind.plan.rawValue
    /// EventKit identifier for calendar events and reminders.
    public var externalIdentifier: String?
    public var createdAt: Date = Date.now
    public var undone: Bool = false
    public var intention: Intention?

    public init(kind: ActionKind, externalIdentifier: String?) {
        self.kindRaw = kind.rawValue
        self.externalIdentifier = externalIdentifier
    }

    public var kind: ActionKind {
        get { ActionKind(rawValue: kindRaw) ?? .plan }
        set { kindRaw = newValue.rawValue }
    }
}

/// Something Oriel has learned. Each one can be switched off in Memory & brains.
@Model
public final class Memory {
    public var id: UUID = UUID()
    public var statement: String = ""
    public var source: String = ""
    public var enabled: Bool = true
    public var createdAt: Date = Date.now
    /// Stable name for learned memories ("skip.addReminder"), so they're updated, not duplicated.
    /// Empty for memories the person typed.
    public var key: String = ""

    public init(statement: String, source: String, key: String = "") {
        self.statement = statement
        self.source = source
        self.key = key
    }
}
