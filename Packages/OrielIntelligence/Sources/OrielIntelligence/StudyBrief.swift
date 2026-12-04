import Foundation
import OrielModel

/// What the person told plan setup about one exam or assignment. Saved on the intention,
/// so "Make a new plan" reuses it.
public struct StudyBrief: Codable, Equatable, Sendable {
    public enum Format: String, Codable, CaseIterable, Sendable {
        case multipleChoice, written, essay, oral, practical, notSure
    }

    public enum Technique: String, Codable, CaseIterable, Sendable {
        case summaries, flashcards, practiceQuestions, mindMaps, explainOutLoud, rereading
    }

    public var format: Format = .notSure
    /// Topics in the person's words ("kinship, rituals, fieldwork methods").
    public var topics: String = ""
    /// Text read from syllabus, notes or slides (capped; see `materialLimit`).
    public var materialText: String = ""
    public var materialNames: [String] = []
    public var hasPastExams: Bool = false
    public var pastExamText: String = ""
    public var techniques: [Technique] = []
    public var minutesPerDay: Int = 60
    public var useCalendar: Bool = true

    /// Characters of material sent to the on-device model (≈1,000 tokens of its 8k context).
    public static let materialLimit = 3_500

    public init() {}

    /// Topics as a list: from what was typed, split on commas, semicolons and new lines.
    public var topicList: [String] {
        topics.components(separatedBy: CharacterSet(charactersIn: ",;\n•"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count > 1 }
    }
}

public extension Intention {
    var brief: StudyBrief? {
        get { briefJSON.flatMap { try? JSONDecoder().decode(StudyBrief.self, from: $0) } }
        set { briefJSON = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    /// An exam, test or quiz, saved as an event or deadline. Plan setup asks exam questions.
    var isExam: Bool {
        let words = ["exam", "examen", "test", "quiz", "parcial", "final", "midterm", "prueba", "control", "oposición", "oposicion"]
        let text = (title + " " + (givenItem?.text ?? "")).lowercased()
        return words.contains { text.contains($0) }
    }

    /// Things worth a study or work plan: exams, assignments and deadlines.
    var wantsStudyPlan: Bool { isExam || kind == .assignment || kind == .deadline }
}
