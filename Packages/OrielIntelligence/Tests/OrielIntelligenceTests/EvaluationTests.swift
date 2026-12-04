import Foundation
import FoundationModels
import Testing
@testable import OrielIntelligence

/// Runs the real on-device model over the evaluation set (architecture spec, section 9).
/// Only runs on a device or Mac with Apple Intelligence enabled. Grow the set to 100+
/// real samples before launch; re-run after every prompt or schema change.
@Suite(.enabled(if: SystemLanguageModel.default.isAvailable, "Needs Apple Intelligence"),
       .timeLimit(.minutes(20)))
struct EvaluationTests {
    struct Sample: Decodable {
        var id: String
        var language: String
        var text: String
        var expectedKind: String
        var expectedDate: String
        var titleKeywords: [String]
    }

    static let today = ISO8601DateFormatter().date(from: "2026-12-04T10:00:00Z")!

    static func samples() throws -> [Sample] {
        let url = try #require(Bundle.module.url(forResource: "evaluation-set", withExtension: "json"))
        return try JSONDecoder().decode([Sample].self, from: Data(contentsOf: url))
    }

    @Test func kindDateAndTitleAccuracy() async throws {
        let reader = OnDeviceReader()
        let samples = try Self.samples()
        var kindHits = 0, dateHits = 0, titleHits = 0
        var misses: [String] = []

        for sample in samples {
            let reading = try await reader.readFully(ReadingInput(text: sample.text), today: Self.today)
            let kindOK = reading.kind.rawValue == sample.expectedKind
            let dateOK = reading.date == sample.expectedDate
            let titleOK = sample.titleKeywords.allSatisfy { reading.title.localizedCaseInsensitiveContains($0) }
            kindHits += kindOK ? 1 : 0
            dateHits += dateOK ? 1 : 0
            titleHits += titleOK ? 1 : 0
            if !(kindOK && dateOK) {
                misses.append("\(sample.id): kind \(reading.kind.rawValue), date '\(reading.date)'")
            }
        }

        let n = Double(samples.count)
        let kind = Double(kindHits) / n, date = Double(dateHits) / n, title = Double(titleHits) / n
        print("Evaluation over \(samples.count) samples — kind \(kind), date \(date), title \(title)")
        misses.forEach { print("  miss \($0)") }

        // PRD target: 85% of cards need no edit. Kind and date are the fields that matter most.
        #expect(kind >= 0.85)
        #expect(date >= 0.85)
    }
}
