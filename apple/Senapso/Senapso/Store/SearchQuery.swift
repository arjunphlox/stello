import Foundation

/// A search box entry split into the words to look for and an optional time ("from March",
/// "in 2025", "last week"). Rules only, so it runs instantly on every keystroke.
nonisolated struct SearchQuery: Equatable, Sendable {
    /// Lowercased words left after the time phrase is taken out.
    let words: [String]
    let time: SearchTime?
    /// The time phrase as typed ("from march"), kept when a suggested word replaces the words.
    var timeText: String? = nil

    var isEmpty: Bool { words.isEmpty && time == nil }

    /// Every word must appear somewhere in the item's text.
    func matchesWords(_ blob: String) -> Bool {
        words.allSatisfy { blob.contains($0) }
    }

    func matchesTime(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let time else { return true }
        return time.contains(date, now: now, calendar: calendar)
    }

    static func parse(_ raw: String) -> SearchQuery {
        var tokens = raw.lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "," })
            .map(String.init)
        let taken = takeTime(from: &tokens)
        return SearchQuery(words: tokens, time: taken?.time, timeText: taken?.text)
    }

    /// The search after tapping a suggested word: that word, plus any time phrase.
    func replacingWords(with word: String) -> String {
        [word, timeText].compactMap { $0 }.joined(separator: " ")
    }

    // MARK: - Time phrases

    private static let leadIns: Set<String> = ["from", "in", "during", "around", "on"]
    private static let months: [String: Int] = [
        "january": 1, "jan": 1, "february": 2, "feb": 2, "march": 3, "april": 4, "apr": 4,
        "may": 5, "june": 6, "jun": 6, "july": 7, "jul": 7, "august": 8, "aug": 8,
        "september": 9, "sept": 9, "sep": 9, "october": 10, "oct": 10,
        "november": 11, "nov": 11, "december": 12, "dec": 12,
    ]

    /// Finds the first time phrase, removes it (and a "from"/"in" before it) from `tokens`.
    private static func takeTime(from tokens: inout [String]) -> (time: SearchTime, text: String)? {
        for i in tokens.indices {
            let word = tokens[i]
            var found: (SearchTime, Int)?   // time, tokens used from i
            let next = i + 1 < tokens.count ? tokens[i + 1] : nil

            if let month = months[word] {
                // "may" alone is too often a plain word; it needs a lead-in or a year.
                let year = next.flatMap(year(from:))
                let hasLeadIn = i > 0 && leadIns.contains(tokens[i - 1])
                if word != "may" || year != nil || hasLeadIn {
                    found = (.month(month, year: year), year == nil ? 1 : 2)
                }
            } else if let y = year(from: word) {
                found = (.year(y), 1)
            } else if word == "today" {
                found = (.relative(.today), 1)
            } else if word == "yesterday" {
                found = (.relative(.yesterday), 1)
            } else if (word == "last" || word == "this"), let next,
                      let unit = SearchTime.Unit(rawValue: next) {
                found = (.relative(word == "last" ? .last(unit) : .this(unit)), 2)
            }

            guard let (time, used) = found else { continue }
            var start = i
            if start > 0, leadIns.contains(tokens[start - 1]) { start -= 1 }
            let text = tokens[start..<(i + used)].joined(separator: " ")
            tokens.removeSubrange(start..<(i + used))
            return (time, text)
        }
        return nil
    }

    private static func year(from word: String) -> Int? {
        guard word.count == 4, let y = Int(word), (1990...2100).contains(y) else { return nil }
        return y
    }
}

nonisolated enum SearchTime: Equatable, Sendable {
    /// A month in any year when `year` is nil ("from March" finds every March).
    case month(Int, year: Int?)
    case year(Int)
    case relative(Relative)

    enum Unit: String, Sendable { case week, month, year }
    enum Relative: Equatable, Sendable {
        case today, yesterday
        case last(Unit), this(Unit)
    }

    func contains(_ date: Date, now: Date, calendar: Calendar) -> Bool {
        let parts = calendar.dateComponents([.year, .month], from: date)
        switch self {
        case .month(let m, let y):
            return parts.month == m && (y == nil || parts.year == y)
        case .year(let y):
            return parts.year == y
        case .relative(let r):
            guard let interval = r.interval(now: now, calendar: calendar) else { return false }
            return interval.contains(date)
        }
    }
}

nonisolated extension SearchTime.Relative {
    func interval(now: Date, calendar: Calendar) -> DateInterval? {
        func unitInterval(_ unit: SearchTime.Unit, back: Int) -> DateInterval? {
            let component: Calendar.Component = switch unit {
            case .week: .weekOfYear
            case .month: .month
            case .year: .year
            }
            guard let shifted = calendar.date(byAdding: component, value: -back, to: now) else { return nil }
            return calendar.dateInterval(of: component, for: shifted)
        }
        switch self {
        case .today: return calendar.dateInterval(of: .day, for: now)
        case .yesterday:
            guard let y = calendar.date(byAdding: .day, value: -1, to: now) else { return nil }
            return calendar.dateInterval(of: .day, for: y)
        case .this(let unit): return unitInterval(unit, back: 0)
        case .last(let unit): return unitInterval(unit, back: 1)
        }
    }
}
