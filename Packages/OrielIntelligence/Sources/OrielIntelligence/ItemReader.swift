import Foundation
import FoundationModels
import PDFKit
import UIKit

/// What the reader needs from a given item. Built from a GivenItem and its attachments.
public struct ReadingInput: Sendable {
    public var text: String
    public var images: [Data]
    public var pdfs: [Data]

    public init(text: String, images: [Data] = [], pdfs: [Data] = []) {
        self.text = text
        self.images = images
        self.pdfs = pdfs
    }
}

/// Why reading couldn't produce a card. Each maps to a row in UX spec section 8.
/// What a live reading sends: snapshots while the model writes, then the finished reading.
/// Snapshots are handed from the reading task to the main actor and never mutated, so this is safe.
public enum ReadingEvent: @unchecked Sendable {
    case partial(ItemReading.PartiallyGenerated)
    case complete(ItemReading)
}

public enum ReadingFailure: Error, Equatable, Sendable {
    /// Guardrails blocked it: save as a plain note.
    case blocked
    /// The model declined for its own reasons.
    case refused
    /// Language or locale not supported: save as a note.
    case unsupportedLanguage
    /// Still too long after shortening.
    case tooLong
    /// Apple Intelligence unavailable: keep the item queued.
    case unavailable
    case other(String)
}

/// Anything that can read an item. The real one is on-device; tests use a fake.
public protocol ReadingSource: Sendable {
    /// Streams partial readings so the Understand screen fills in field by field.
    func read(_ input: ReadingInput, today: Date) -> AsyncThrowingStream<ReadingEvent, Error>
    /// One complete reading, for background processing and the evaluation set.
    func readFully(_ input: ReadingInput, today: Date) async throws -> ItemReading
}

/// Reads items with the on-device system model (architecture spec, section 5).
public struct OnDeviceReader: ReadingSource {
    public init() {}

    /// Instructions come only from us, never from user content (prompt-injection rule).
    static let instructions = """
    You read one item that a person gave you: a note, a message, a document or a photo of one.
    Decide what kind of thing it is and pull out its details.
    Only use what the item states. DO NOT guess dates, times, amounts or lengths: \
    leave them empty and list them as unsure.
    Dates may be written in English or Spanish, for example "14 diciembre" or "Dec 14".
    An exam, test or appointment on a day is an event. Homework or work to hand in is an assignment.
    Suggest only actions that clearly help with this item. A greeting or a short plain note needs no actions.
    """

    /// Share of the context window the item itself may use; the rest is instructions,
    /// schema and the answer.
    static let itemBudgetShare = 0.55
    static let maxImages = 2

    public func read(_ input: ReadingInput, today: Date) -> AsyncThrowingStream<ReadingEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let prepared = try await Self.prepare(input)
                    let session = LanguageModelSession(instructions: Self.instructions)
                    let stream = session.streamResponse(generating: ItemReading.self) {
                        Self.promptText(prepared.text, today: today)
                        if let first = prepared.images.first { Attachment(first) }
                        if prepared.images.count > 1 { Attachment(prepared.images[1]) }
                    }
                    for try await snapshot in stream {
                        continuation.yield(.partial(snapshot.content))
                    }
                    // collect() returns the finished response of a stream already read through.
                    let response = try await stream.collect()
                    continuation.yield(.complete(response.content))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.map(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func readFully(_ input: ReadingInput, today: Date) async throws -> ItemReading {
        do {
            let prepared = try await Self.prepare(input)
            let session = LanguageModelSession(instructions: Self.instructions)
            let response = try await session.respond(generating: ItemReading.self) {
                Self.promptText(prepared.text, today: today)
                if let first = prepared.images.first { Attachment(first) }
                if prepared.images.count > 1 { Attachment(prepared.images[1]) }
            }
            return response.content
        } catch {
            throw Self.map(error)
        }
    }

    // MARK: - Preparing the input

    struct Prepared {
        var text: String
        var images: [UIImage]
    }

    /// Relative dates ("due Thursday") need today's date as verified information in the prompt.
    static func promptText(_ text: String, today: Date) -> String {
        let day = today.formatted(.iso8601.year().month().day())
        let weekday = today.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "en_US")))
        return "Today is \(day), a \(weekday).\n\nThe item:\n\(text.isEmpty ? "(see the attached image)" : text)"
    }

    static func prepare(_ input: ReadingInput) async throws -> Prepared {
        var text = input.text
        var images = input.images.compactMap(UIImage.init(data:))

        for pdf in input.pdfs {
            guard let document = PDFDocument(data: pdf) else { continue }
            let pdfText = document.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if pdfText.count > 40 {
                text += "\n\n" + pdfText
            } else {
                // Scanned PDF with no text layer: look at its first pages instead.
                images += firstPages(of: document, count: maxImages)
            }
        }

        images = Array(images.prefix(maxImages)).map { downscaled($0, maxSide: 1024) }
        text = try await fitToBudget(text)
        return Prepared(text: text, images: images)
    }

    /// Never hard-code the context size: ask the model, then shorten until the item fits.
    static func fitToBudget(_ text: String) async throws -> String {
        let model = SystemLanguageModel.default
        let budget = Int(Double(try await model.contextSize) * itemBudgetShare)
        var current = text
        for _ in 0..<5 {
            let tokens = try await model.tokenCount(for: current)
            if tokens <= budget { return current }
            let keep = Int(Double(current.count) * Double(budget) / Double(tokens) * 0.9)
            current = String(current.prefix(max(200, keep)))
        }
        throw ReadingFailure.tooLong
    }

    static func firstPages(of document: PDFDocument, count: Int) -> [UIImage] {
        (0..<min(count, document.pageCount)).compactMap { index in
            guard let page = document.page(at: index) else { return nil }
            return page.thumbnail(of: CGSize(width: 1024, height: 1400), for: .mediaBox)
        }
    }

    static func downscaled(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide else { return image }
        let scale = maxSide / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return UIGraphicsImageRenderer(size: size).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    // MARK: - Errors (iOS 27 types; GenerationError is unavailable with Xcode 27)

    static func map(_ error: Error) -> Error {
        if error is ReadingFailure || error is CancellationError { return error }
        if let modelError = error as? LanguageModelError {
            switch modelError {
            case .guardrailViolation: return ReadingFailure.blocked
            case .refusal: return ReadingFailure.refused
            case .contextSizeExceeded: return ReadingFailure.tooLong
            case .unsupportedLanguageOrLocale: return ReadingFailure.unsupportedLanguage
            default: return ReadingFailure.other(String(describing: modelError))
            }
        }
        if error is SystemLanguageModel.Error { return ReadingFailure.unavailable }
        return ReadingFailure.other(String(describing: error))
    }
}
