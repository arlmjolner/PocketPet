import Foundation

/// A plain, deterministic date finder used when the model returns no date
/// (seen on device: "Examen antropologia 14 diciembre" came back with an empty date).
/// Handles English and Spanish: "14 diciembre", "14 de diciembre de 2026", "December 14",
/// "Dec 14th", "14/12", "14/12/2026", "2026-12-14", "today/hoy", "tomorrow/mañana",
/// plus an optional time ("a las 9:15", "at 10:30", "15:00").
/// A date without a year means its next occurrence from today.
public enum TextDateFinder {
    public struct Match: Equatable, Sendable {
        public var date: String      // YYYY-MM-DD, ready for DateResolver
        public var time: String      // HH:MM or ""
        /// The words that held the date, so they can be removed from a title.
        public var phrase: String
    }

    static let months: [String: Int] = [
        "january": 1, "jan": 1, "enero": 1, "ene": 1,
        "february": 2, "feb": 2, "febrero": 2,
        "march": 3, "mar": 3, "marzo": 3,
        "april": 4, "apr": 4, "abril": 4, "abr": 4,
        "may": 5, "mayo": 5,
        "june": 6, "jun": 6, "junio": 6,
        "july": 7, "jul": 7, "julio": 7,
        "august": 8, "aug": 8, "agosto": 8, "ago": 8,
        "september": 9, "sep": 9, "sept": 9, "septiembre": 9, "setiembre": 9,
        "october": 10, "oct": 10, "octubre": 10,
        "november": 11, "nov": 11, "noviembre": 11,
        "december": 12, "dec": 12, "diciembre": 12, "dic": 12
    ]

    public static func find(in text: String, today: Date, calendar: Calendar = .current) -> Match? {
        let lower = text.lowercased()
        let monthAlternation = months.keys.sorted { $0.count > $1.count }.joined(separator: "|")
        let year = #"(?:,?\s*(?:de\s+)?(\d{4}))?"#

        // 1. "14 diciembre", "14 de diciembre de 2026", "14th December"
        if let m = firstMatch(#"\b(\d{1,2})(?:st|nd|rd|th|º)?\s+(?:de\s+)?("# + monthAlternation + #")\.?\b"# + year, in: lower),
           let day = Int(m[1]), let month = months[m[2]] {
            return build(day: day, month: month, year: Int(m[3]), phrase: m[0], text: lower, today: today, calendar: calendar)
        }
        // 2. "December 14", "Dec 14th, 2026"
        if let m = firstMatch(#"\b("# + monthAlternation + #")\.?\s+(\d{1,2})(?:st|nd|rd|th)?\b"# + year, in: lower),
           let month = months[m[1]], let day = Int(m[2]) {
            return build(day: day, month: month, year: Int(m[3]), phrase: m[0], text: lower, today: today, calendar: calendar)
        }
        // 3. ISO "2026-12-14"
        if let m = firstMatch(#"\b(\d{4})-(\d{1,2})-(\d{1,2})\b"#, in: lower),
           let y = Int(m[1]), let mo = Int(m[2]), let d = Int(m[3]) {
            return build(day: d, month: mo, year: y, phrase: m[0], text: lower, today: today, calendar: calendar)
        }
        // 4. "14/12" or "14/12/2026" (day first, as in Spain and most of Europe)
        if let m = firstMatch(#"\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b"#, in: lower),
           let d = Int(m[1]), let mo = Int(m[2]) {
            var y = Int(m[3])
            if let short = y, short < 100 { y = 2000 + short }
            return build(day: d, month: mo, year: y, phrase: m[0], text: lower, today: today, calendar: calendar)
        }
        // 5. today / tomorrow
        if let m = firstMatch(#"\b(today|hoy|tonight|esta noche)\b"#, in: lower) {
            return relative(0, phrase: m[0], text: lower, today: today, calendar: calendar)
        }
        if let m = firstMatch(#"\b(tomorrow|mañana|manana)\b"#, in: lower),
           !lower.contains("por la mañana"), !lower.contains("de la mañana") {
            return relative(1, phrase: m[0], text: lower, today: today, calendar: calendar)
        }
        return nil
    }

    /// Removes the date words from a title: "Examen antropologia 14 diciembre" → "Examen antropologia".
    public static func strip(_ phrase: String, from title: String) -> String {
        guard !phrase.isEmpty, let range = title.range(of: phrase, options: [.caseInsensitive, .diacriticInsensitive]) else {
            return title
        }
        var result = title
        result.removeSubrange(range)
        result = result.replacingOccurrences(of: #"\s+(?:el|on|for|para|due|del|de)\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        return trimmed.isEmpty ? title : trimmed.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
    }

    // MARK: - Helpers

    private static func build(day: Int, month: Int, year: Int?, phrase: String, text: String,
                              today: Date, calendar: Calendar) -> Match? {
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        var y = year ?? calendar.component(.year, from: today)
        if year == nil,
           let candidate = calendar.date(from: DateComponents(year: y, month: month, day: day)),
           candidate < calendar.startOfDay(for: today) {
            y += 1   // no year given and already past: next occurrence
        }
        guard let date = calendar.date(from: DateComponents(year: y, month: month, day: day)),
              calendar.component(.day, from: date) == day else { return nil }
        return Match(date: iso(date, calendar), time: time(in: text), phrase: phrase.trimmingCharacters(in: .whitespaces))
    }

    private static func relative(_ days: Int, phrase: String, text: String, today: Date, calendar: Calendar) -> Match? {
        guard let date = calendar.date(byAdding: .day, value: days, to: today) else { return nil }
        return Match(date: iso(date, calendar), time: time(in: text), phrase: phrase)
    }

    static func time(in text: String) -> String {
        guard let m = firstMatch(#"\b(?:a las|at|@)?\s*([01]?\d|2[0-3])[:h]([0-5]\d)\b"#, in: text),
              let h = Int(m[1]), let min = Int(m[2]) else { return "" }
        return String(format: "%02d:%02d", h, min)
    }

    private static func iso(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    /// Capture groups of the first match; missing groups are "".
    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { i in
            Range(match.range(at: i), in: text).map { String(text[$0]) } ?? ""
        }
    }
}
