import Foundation
import FoundationModels
import SwiftData
import OrielModel

/// Ask (UX spec 3.8): questions about the person's own things, answered on device.
/// The model never sees the whole store: it calls `SearchThingsTool`, which returns
/// at most eight short lines.
@MainActor
public final class AskService {
    private let container: ModelContainer
    private let now: () -> Date
    private var session: LanguageModelSession?

    static let instructions = """
    You answer questions about the things a person saved in Oriel: assignments, events, deadlines, bills, ideas and notes.
    Always search with the searchThings tool before answering. Answer only from what the tool returns.
    If nothing matches, say you couldn't find it. Answer in one to three short sentences, in the question's language.
    """

    public init(container: ModelContainer, now: @escaping () -> Date = Date.init) {
        self.container = container
        self.now = now
    }

    /// Streams the answer as it's written.
    public func ask(_ question: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { @MainActor in
                do {
                    let session = self.session ?? self.newSession()
                    self.session = session
                    let prompt = "Today is \(self.now().formatted(.iso8601.year().month().day())).\nQuestion: \(question)"
                    for try await snapshot in session.streamResponse(to: prompt) {
                        continuation.yield(snapshot.content)
                    }
                    continuation.finish()
                } catch LanguageModelError.contextSizeExceeded {
                    // Long conversation: start fresh and tell the view to retry once.
                    self.session = nil
                    continuation.finish(throwing: ReadingFailure.tooLong)
                } catch {
                    continuation.finish(throwing: OnDeviceReader.map(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func reset() { session = nil }

    private func newSession() -> LanguageModelSession {
        LanguageModelSession(tools: [SearchThingsTool(container: container, now: now())],
                             instructions: Self.instructions)
    }
}

/// Searches intentions and their original text. Runs in its own ModelContext.
struct SearchThingsTool: Tool {
    let name = "searchThings"
    let description = "Searches the person's saved things by words and, optionally, by how soon they're due."

    let container: ModelContainer
    let now: Date

    @Generable
    struct Arguments {
        @Guide(description: "A few words to look for, or empty to match everything")
        var query: String
        @Guide(description: "Only things due within this many days from today; 0 means any date", .range(0...365))
        var withinDays: Int
    }

    func call(arguments: Arguments) async throws -> String {
        let lines = await MainActor.run { Self.search(container: container, arguments: arguments, now: now) }
        return lines.isEmpty ? "No matching things." : lines.joined(separator: "\n")
    }

    @MainActor
    static func search(container: ModelContainer, arguments: Arguments, now: Date) -> [String] {
        let context = ModelContext(container)
        let all = (try? context.fetch(FetchDescriptor<Intention>(predicate: #Predicate { !$0.archived }))) ?? []
        let words = arguments.query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        let end = Calendar.current.date(byAdding: .day, value: arguments.withinDays, to: now)

        return all
            .filter { intention in
                if arguments.withinDays > 0 {
                    guard let due = intention.dueDate, let end, due <= end, due >= Calendar.current.startOfDay(for: now) else { return false }
                }
                guard !words.isEmpty else { return true }
                let haystack = ([intention.title, intention.givenItem?.text ?? ""] + intention.fields.values)
                    .joined(separator: " ").lowercased()
                return words.contains { haystack.contains($0) }
            }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
            .prefix(8)
            .map(line)
    }

    static func line(_ i: Intention) -> String {
        var parts = ["\(i.kind.rawValue): \(i.title)"]
        if let due = i.dueDate { parts.append("due \(due.formatted(.iso8601.year().month().day()))") }
        for (k, v) in i.fields.sorted(by: { $0.key < $1.key }) { parts.append("\(k) \(v)") }
        let steps = i.steps ?? []
        if !steps.isEmpty { parts.append("\(steps.filter { $0.doneAt != nil }.count) of \(steps.count) steps done") }
        return parts.joined(separator: "; ")
    }
}
