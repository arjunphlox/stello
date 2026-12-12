import Foundation
import Testing
@testable import Senapso

@Suite("Search query")
struct SearchQueryTests {
    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private static func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    @Test("A month phrase leaves the other words")
    func monthPhrase() {
        let q = SearchQuery.parse("that blue packaging from March")
        #expect(q.words == ["that", "blue", "packaging"])
        #expect(q.time == .month(3, year: nil))
    }

    @Test("Month with year, year alone, last week")
    func otherPhrases() {
        #expect(SearchQuery.parse("posters in march 2025").time == .month(3, year: 2025))
        #expect(SearchQuery.parse("2024 type specimens").time == .year(2024))
        #expect(SearchQuery.parse("fonts last week").time == .relative(.last(.week)))
        #expect(SearchQuery.parse("fonts last week").words == ["fonts"])
    }

    @Test("May alone stays a word")
    func mayStaysAWord() {
        let q = SearchQuery.parse("may be useful")
        #expect(q.time == nil)
        #expect(q.words == ["may", "be", "useful"])
        #expect(SearchQuery.parse("saves from may").time == .month(5, year: nil))
    }

    @Test("Time matches the saved date")
    func timeMatches() {
        let q = SearchQuery.parse("from march")
        #expect(q.matchesTime(Self.date(2025, 3, 10), calendar: Self.calendar))
        #expect(q.matchesTime(Self.date(2023, 3, 30), calendar: Self.calendar))
        #expect(!q.matchesTime(Self.date(2025, 4, 1), calendar: Self.calendar))
    }

    @Test("Every word must appear, in any order")
    func wordsInAnyOrder() {
        let blue = Item(title: "Blue tin packaging")
        let red = Item(title: "Red packaging")
        let result = ItemFilter.apply([blue, red], searchText: "packaging blue", selectedTagNames: [])
        #expect(result.map(\.title) == ["Blue tin packaging"])
    }

    @Test("The time phrase narrows word matches")
    func timeNarrowsWords() {
        let now = Self.date(2026, 12, 1)
        let box = Item(title: "Blue packaging box", addedAt: Self.date(2026, 3, 9))
        let late = Item(title: "Blue packaging, later", addedAt: Self.date(2026, 6, 9))
        let result = ItemFilter.apply([box, late], searchText: "blue packaging from march",
                                      selectedTagNames: [], now: now)
        #expect(result.map(\.title) == ["Blue packaging box"])
    }

    @Test("A tapped word keeps the time phrase")
    func tappedWordKeepsTime() {
        #expect(SearchQuery.parse("cappuccino place from march").replacingWords(with: "espresso") == "espresso from march")
        #expect(SearchQuery.parse("cappuccino place").replacingWords(with: "espresso") == "espresso")
    }

    @Test("Suggested words are single, new and specific")
    func suggestedWordsCleaned() {
        let words = SearchSuggestions.clean(["Coffee", "coffee shop", "design", "Latte!", "cup"], excluding: ["shop"])
        #expect(words == ["coffee", "latte", "cup"])
    }
}
