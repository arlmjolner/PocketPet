import Foundation
import UIKit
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
    For questions about time ("this week", "this month", "tomorrow"), leave the query empty and set withinDays.
    For questions about a subject ("my essay", "the exam"), put the subject words in the query.
    Say dates the way the tool writes them, like "Monday 14 December", never as numbers.
    The question may contain typos. Work out what was meant and always write correctly spelled words.
    Never copy a misspelled word from the question.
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
                    let prompt = "Today is \(self.now().formatted(.iso8601.year().month().day())).\nQuestion: \(Self.correctingTypos(question))"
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

    /// Fixes obvious misspellings with the system spell checker (seen on device: "When is my
    /// nect exam" came back as "Your nect exam is…"). Only replaces a word when the checker
    /// is confident: one guess, or the first guess for a short word.
    static func correctingTypos(_ text: String) -> String {
        let checker = UITextChecker()
        let language = Locale.preferredLanguages.first.map { String($0.prefix(2)) } == "es" ? "es" : "en"
        var result = text
        var offset = 0
        let ns = text as NSString
        while offset < ns.length {
            let range = checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: ns.length),
                                                      startingAt: offset, wrap: false, language: language)
            guard range.location != NSNotFound else { break }
            let word = ns.substring(with: range)
            if let guess = checker.guesses(forWordRange: range, in: text, language: language)?.first,
               word.count >= 3 {
                result = result.replacingOccurrences(of: word, with: guess)
            }
            offset = range.location + range.length
        }
        return result
    }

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
        @Guide(description: "Subject words to look for, such as exam or essay. Never time words like week or month. Empty to match everything")
        var query: String
        @Guide(description: "Only things due within this many days from today; 0 means any date", .range(0...365))
        var withinDays: Int
    }

    func call(arguments: Arguments) async throws -> String {
        let lines = await MainActor.run { Self.search(container: container, arguments: arguments, now: now) }
        return lines.isEmpty ? "No matching things." : lines.joined(separator: "\n")
    }

    /// Words that describe time or the question itself, never a thing's title
    /// (seen on device: "This month?" searched for the word "month" and found nothing).
    static let timeWords: [String: Int] = [
        "today": 1, "hoy": 1, "tonight": 1, "tomorrow": 2, "mañana": 2, "manana": 2,
        "week": 7, "weeks": 14, "semana": 7, "semanas": 14,
        "month": 31, "months": 62, "mes": 31, "meses": 62, "year": 365, "año": 365
    ]
    static let stopWords: Set<String> = [
        "what", "whats", "what's", "when", "which", "is", "are", "do", "does", "i", "my", "have", "has", "due",
        "this", "next", "the", "a", "an", "for", "in", "on", "of", "to", "anything", "things", "thing",
        "qué", "que", "cuándo", "cuando", "tengo", "mis", "mi", "el", "la", "los", "las", "de", "del", "en",
        "este", "esta", "próximo", "proximo", "próxima", "proxima", "hay", "algo", "cosas", "para", "vence", "entregar"
    ]

    @MainActor
    static func search(container: ModelContainer, arguments: Arguments, now: Date) -> [String] {
        // The main context, not a new one: a new context can't see changes that haven't been
        // saved yet, so something given a moment ago was missing from answers (found by tests).
        let context = container.mainContext
        let all = (try? context.fetch(FetchDescriptor<Intention>(predicate: #Predicate { !$0.archived }))) ?? []
        let raw = arguments.query.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted.subtracting(CharacterSet(charactersIn: "'’")))
            .filter { !$0.isEmpty }
        var withinDays = arguments.withinDays
        for word in raw { if let days = timeWords[word], withinDays == 0 { withinDays = days } }
        let words = raw.filter { timeWords[$0] == nil && !stopWords.contains($0) && $0.count > 1 }

        func run(_ words: [String]) -> [Intention] {
            let start = Calendar.current.startOfDay(for: now)
            let end = Calendar.current.date(byAdding: .day, value: withinDays, to: start)
            return all.filter { intention in
                if withinDays > 0 {
                    guard let due = intention.dueDate, let end, due >= start, due < end else { return false }
                }
                guard !words.isEmpty else { return true }
                let haystack = ([intention.title, intention.givenItem?.text ?? ""] + intention.fields.values)
                    .joined(separator: " ").lowercased()
                    .folding(options: .diacriticInsensitive, locale: nil)
                return words.contains { haystack.contains($0.folding(options: .diacriticInsensitive, locale: nil)) }
            }
        }

        // Words first; if they match nothing, fall back to everything in the time window.
        var found = run(words)
        if found.isEmpty && !words.isEmpty && withinDays > 0 { found = run([]) }
        return found
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
            .prefix(8)
            .map { line($0, now: now) }
    }

    static func line(_ i: Intention, now: Date) -> String {
        var parts = ["\(i.kind.rawValue): \(i.title)"]
        if let due = i.dueDate {
            let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now),
                                                       to: Calendar.current.startOfDay(for: due)).day ?? 0
            // Written the way people say it, so answers don't read "2026-12-14".
            let spoken = due.formatted(.dateTime.weekday(.wide).day().month(.wide))
            let when = days == 0 ? "today" : days == 1 ? "tomorrow" : days < 0 ? "\(-days) days ago" : "in \(days) days"
            parts.append("due \(spoken) (\(when))")
        }
        for (k, v) in i.fields.sorted(by: { $0.key < $1.key }) { parts.append("\(k) \(v)") }
        let steps = i.steps ?? []
        if !steps.isEmpty { parts.append("\(steps.filter { $0.doneAt != nil }.count) of \(steps.count) steps done") }
        return parts.joined(separator: "; ")
    }
}
