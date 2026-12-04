import Foundation
import SwiftData
import OrielModel

/// Turns queued GivenItems into Intentions (architecture spec, section 5, steps 1–5).
/// Nothing is written outside Oriel here: Calendar and Reminders wait for Confirm.
@MainActor
public final class UnderstandingService {
    private let context: ModelContext
    private let reader: ReadingSource
    private let now: () -> Date
    private var running = false

    public init(context: ModelContext, reader: ReadingSource = OnDeviceReader(), now: @escaping () -> Date = Date.init) {
        self.context = context
        self.reader = reader
        self.now = now
    }

    // MARK: Inputs

    public static func input(for item: GivenItem) -> ReadingInput {
        let files = item.attachments ?? []
        return ReadingInput(
            text: item.text,
            images: files.filter { $0.kind == .image }.compactMap(\.data),
            pdfs: files.filter { $0.kind == .pdf }.compactMap(\.data)
        )
    }

    /// Live reading for the Understand screen.
    public func stream(for item: GivenItem) -> AsyncThrowingStream<ReadingEvent, Error> {
        item.status = .understanding
        return reader.read(Self.input(for: item), today: now())
    }

    /// Live reading that also saves the result: partial snapshots go to `onPartial`,
    /// the last snapshot becomes the Intention. Failures are handled and rethrown.
    @discardableResult
    public func understand(_ item: GivenItem,
                           onPartial: (ItemReading.PartiallyGenerated) -> Void) async throws -> Intention {
        var finished: ItemReading?
        do {
            for try await event in stream(for: item) {
                switch event {
                case .partial(let snapshot): onPartial(snapshot)
                case .complete(let reading): finished = reading
                }
            }
            guard let reading = finished else { throw ReadingFailure.other("The reading ended without a result") }
            let intention = apply(reading, to: item)
            try? context.save()
            return intention
        } catch {
            handle(error, for: item)
            try? context.save()
            throw error
        }
    }

    // MARK: Background queue

    /// Reads every queued item, one at a time. Call when the app becomes active and AI is available.
    public func processQueue() async {
        guard !running else { return }
        running = true
        defer { running = false }

        let queued = GivenStatus.queued.rawValue
        let descriptor = FetchDescriptor<GivenItem>(
            predicate: #Predicate { $0.statusRaw == queued },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        guard let items = try? context.fetch(descriptor) else { return }

        for item in items {
            if Task.isCancelled { return }
            item.status = .understanding
            do {
                let reading = try await reader.readFully(Self.input(for: item), today: now())
                apply(reading, to: item)
            } catch ReadingFailure.unavailable {
                item.status = .queued
                return
            } catch {
                handle(error, for: item)
            }
            try? context.save()
        }
    }

    // MARK: Outputs

    /// Creates (or updates) the Intention for a finished reading.
    @discardableResult
    public func apply(_ reading: ItemReading, to item: GivenItem) -> Intention {
        let intention = item.intention ?? Intention(kind: .note, title: "")
        if item.intention == nil {
            context.insert(intention)
            intention.givenItem = item
        }
        intention.kind = IntentionKind(rawValue: reading.kind.rawValue) ?? .note
        intention.title = reading.title.isEmpty ? Self.fallbackTitle(item.text) : reading.title

        var unsure = Set(reading.unsureFields.map { $0.lowercased() })
        var resolved = DateResolver.resolve(date: reading.date, time: reading.time, today: now())
        if let found = TextDateFinder.find(in: item.text, today: now()) {
            if resolved.date == nil {
                // The model missed a date that is plainly written: use ours, it's not a guess.
                resolved = DateResolver.resolve(date: found.date, time: found.time, today: now())
                if resolved.date != nil { unsure.remove("date"); unsure.remove("time") }
            }
            intention.title = TextDateFinder.strip(found.phrase, from: intention.title)
        }
        intention.dueDate = resolved.date
        if resolved.isPast { unsure.insert("date") }
        // A missing date is only worth checking for things that normally have one.
        if resolved.date == nil, [.note, .idea].contains(intention.kind) {
            unsure.remove("date"); unsure.remove("time")
        }
        intention.unsureFieldsJSON = try? JSONEncoder().encode(Array(unsure).sorted())

        var fields: [String: String] = [:]
        if !reading.amount.isEmpty { fields["amount"] = reading.amount }
        if !reading.length.isEmpty { fields["length"] = reading.length }
        intention.fields = fields

        // Memories can start a suggestion unchecked; the person can still tick it.
        let memory = MemoryService(context: context)
        let allowed = Self.allowedActions(kind: intention.kind, hasDate: resolved.date != nil)
        var seen = Set<String>()
        let suggestions = reading.suggestedActions
            .filter { allowed.contains($0.kind.rawValue) && seen.insert($0.kind.rawValue).inserted }
            .map {
            SuggestedActionRecord(kind: $0.kind.rawValue, label: $0.label,
                                  selected: !memory.prefersWithout($0.kind.rawValue))
        }
        intention.suggestionsJSON = try? JSONEncoder().encode(suggestions)
        intention.updatedAt = now()
        item.status = .understood
        return intention
    }

    /// Failures never lose the item (UX spec section 8).
    public func handle(_ error: Error, for item: GivenItem) {
        switch error {
        case ReadingFailure.unavailable:
            item.status = .queued
        case ReadingFailure.blocked, ReadingFailure.unsupportedLanguage, ReadingFailure.refused:
            item.status = .note
            let note = Intention(kind: .note, title: Self.fallbackTitle(item.text))
            context.insert(note)
            note.givenItem = item
        default:
            item.status = .failed
        }
    }

    /// Which suggestions make sense, whatever the model proposed (seen on device:
    /// "Add note to calendar" for "Hola"). Calendar needs a date; notes get nothing
    /// unless dated; one suggestion per kind.
    nonisolated static func allowedActions(kind: IntentionKind, hasDate: Bool) -> Set<String> {
        switch kind {
        case .note: hasDate ? ["addReminder"] : []
        case .idea: ["makePlan"]
        case .event: hasDate ? ["addToCalendar", "addReminder"] : []
        case .bill: hasDate ? ["addToCalendar", "addReminder"] : ["addReminder"]
        case .assignment, .deadline: hasDate ? ["addToCalendar", "addReminder", "makePlan"] : ["addReminder", "makePlan"]
        }
    }

    static func fallbackTitle(_ text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace).prefix(6).joined(separator: " ")
        return words.isEmpty ? String(localized: "Something you gave me") : words
    }
}

/// Stored form of a suggestion: what the model suggested and whether the user kept it checked.
public struct SuggestedActionRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: String { kind + label }
    public var kind: String
    public var label: String
    public var selected: Bool
}

public extension Intention {
    var suggestions: [SuggestedActionRecord] {
        get { suggestionsJSON.flatMap { try? JSONDecoder().decode([SuggestedActionRecord].self, from: $0) } ?? [] }
        set { suggestionsJSON = try? JSONEncoder().encode(newValue) }
    }

    var unsureFields: Set<String> {
        get { Set(unsureFieldsJSON.flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []) }
        set { unsureFieldsJSON = try? JSONEncoder().encode(Array(newValue).sorted()) }
    }
}
