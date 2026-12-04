import Foundation
import Vision
import PDFKit
import UIKit

/// Reads text from a syllabus, notes, slides or past exams, on the iPhone:
/// PDF text directly, and Vision text recognition for photos and scanned pages.
public enum MaterialReader {
    public static func text(fromImage data: Data) async -> String {
        guard let image = UIImage(data: data)?.cgImage else { return "" }
        return await recognize(image)
    }

    public static func text(fromPDF data: Data, maxPages: Int = 15) async -> String {
        guard let document = PDFDocument(data: data) else { return "" }
        let direct = document.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if direct.count > 40 { return direct }
        // A scanned PDF has no text layer: read each page as a picture.
        var pages: [String] = []
        for index in 0..<min(document.pageCount, maxPages) {
            guard let page = document.page(at: index) else { continue }
            let thumbnail = page.thumbnail(of: CGSize(width: 1600, height: 2200), for: .mediaBox)
            if let cg = thumbnail.cgImage { pages.append(await recognize(cg)) }
        }
        return pages.joined(separator: "\n")
    }

    static func recognize(_ image: CGImage) async -> String {
        // Off the main thread; Vision's perform is synchronous.
        await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["es-ES", "en-US"]
            request.usesLanguageCorrection = true
            try? VNImageRequestHandler(cgImage: image).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }.value
    }

    /// Keeps the most useful part of long material within the model's budget:
    /// the start (usually the topic list) plus lines that look like headings.
    public static func condense(_ text: String, limit: Int = StudyBrief.materialLimit) -> String {
        let cleaned = text.replacingOccurrences(of: #"[ \t]+"#, with: " ", options: .regularExpression)
        guard cleaned.count > limit else { return cleaned }
        let lines = cleaned.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let headings = lines.filter { line in
            line.count < 80 && (line.range(of: #"^(\d+[.)]|tema|unit|unidad|chapter|cap[ií]tulo|bloque|section)"#,
                                           options: [.regularExpression, .caseInsensitive]) != nil)
        }
        var result = String(cleaned.prefix(limit / 2))
        for heading in headings where result.count + heading.count + 1 < limit {
            if !result.contains(heading) { result += "\n" + heading }
        }
        return String(result.prefix(limit))
    }
}
