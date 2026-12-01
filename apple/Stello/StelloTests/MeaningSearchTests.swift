import Foundation
import Testing
@testable import Stello

@Suite("Meaning search")
struct MeaningSearchTests {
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

    @Test("Meaning hits join word hits, and the time phrase narrows both")
    func meaningHitsJoin() {
        let now = Self.date(2026, 12, 1)
        let tin = Item(title: "Teal tea tin", addedAt: Self.date(2026, 3, 4))
        let box = Item(title: "Blue packaging box", addedAt: Self.date(2026, 3, 9))
        let late = Item(title: "Blue packaging, later", addedAt: Self.date(2026, 6, 9))
        let other = Item(title: "Kerning notes", addedAt: Self.date(2026, 3, 1))
        let result = ItemFilter.apply(
            [tin, box, late, other], searchText: "blue packaging from march",
            selectedTagNames: [], meaningHits: [tin.id], now: now
        )
        #expect(Set(result.map(\.title)) == ["Teal tea tin", "Blue packaging box"])
    }

    @Test("Fingerprints put close meanings closer")
    func fingerprintsRankByMeaning() async {
        let store = MeaningStore()
        guard store.isAvailable else { return }
        let espresso = UUID(), cafe = UUID(), type = UUID()
        await store.update([
            // The on-device model leans on shared words, so the close pair shares some.
            MeaningSource(id: espresso, stamp: .now, text: "Coffee shop branding. Espresso bar menu, coffee"),
            MeaningSource(id: cafe, stamp: .now, text: "Cafe logo and coffee cup packaging. Coffee, branding"),
            MeaningSource(id: type, stamp: .now, text: "Serif typeface specimen. Fonts, typography"),
        ])
        let near = await store.closeness(espresso, cafe) ?? 0
        let far = await store.closeness(espresso, type) ?? 0
        #expect(near > far)
        await store.keepOnly([type])
        #expect(await store.count == 1)
    }
}
