import Testing
import Foundation
@testable import Stello

@Suite("Widgets: On this day + cache")
struct WidgetSnapshotTests {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return c
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    private func c(_ slug: String, _ d: Date, cover: Bool = true) -> OnThisDay.Candidate {
        .init(slug: slug, addedAt: d, hasCover: cover)
    }

    @Test("Only the same day in earlier years, never this year")
    func sameDayEarlierYears() {
        let all = [c("a", date(2025, 12, 1)), c("b", date(2026, 12, 1, 8)), c("c", date(2024, 12, 2)), c("d", date(2023, 12, 1))]
        let p = OnThisDay.pick(all, day: date(2026, 12, 1), calendar: cal)
        #expect(p.slugs == ["a", "d"])
        #expect(p.near == false)
    }

    @Test("Every year once before any year twice, newest year first, pictures first")
    func spreadAcrossYears() {
        let all = [
            c("25-plain", date(2025, 12, 1, 9), cover: false), c("25-pic", date(2025, 12, 1, 8)),
            c("25-pic2", date(2025, 12, 1, 7)), c("24-pic", date(2024, 12, 1)),
        ]
        let p = OnThisDay.pick(all, day: date(2026, 12, 1), limit: 3, calendar: cal)
        #expect(p.slugs == ["25-pic", "24-pic", "25-pic2"])
    }

    @Test("Nothing on the day: up to 3 days either side, nearest first")
    func nearbyDays() {
        let all = [c("far", date(2025, 12, 5)), c("two", date(2025, 11, 29)), c("one", date(2024, 12, 2))]
        let p = OnThisDay.pick(all, day: date(2026, 12, 1), calendar: cal)
        #expect(p.slugs == ["one", "two"])
        #expect(p.near == true)
    }

    @Test("Nearby days cross the year end")
    func nearbyAcrossNewYear() {
        let p = OnThisDay.pick([c("nye", date(2024, 12, 31))], day: date(2026, 1, 1), calendar: cal)
        #expect(p.slugs == ["nye"])
        #expect(p.near)
    }

    @Test("A Feb 29 save shows on Feb 28 in other years")
    func leapDay() {
        let p = OnThisDay.pick([c("leap", date(2024, 2, 29))], day: date(2026, 2, 28), calendar: cal)
        #expect(p.slugs == ["leap"])
        #expect(p.near == false)
    }

    @Test("Empty library: nothing, not near")
    func empty() {
        let p = OnThisDay.pick([], day: date(2026, 12, 1), calendar: cal)
        #expect(p.slugs.isEmpty)
        #expect(!p.near)
    }

    @Test("Widget links round-trip, other links are not ours")
    func links() {
        #expect(WidgetCache.parse(WidgetCache.itemLink("hello-world-1a2b")) == .item("hello-world-1a2b"))
        #expect(WidgetCache.parse(WidgetCache.canvasLink("library")) == .canvas("library"))
        #expect(WidgetCache.parse(URL(string: "file:///tmp/a.md")!) == nil)
        #expect(WidgetCache.parse(URL(string: "stello://item/")!) == nil)
    }

    @Test("The snapshot is plain JSON that reads back the same")
    func snapshotRoundTrip() throws {
        let snap = WidgetSnapshot(
            generatedAt: date(2026, 12, 1),
            days: ["2026-12-01": .init(entries: [.init(slug: "a", title: "A", domain: "a.com", kind: "website",
                                                      addedAt: date(2025, 12, 1), thumb: "a-1.jpg", aspect: 1.5)], near: false)],
            canvases: [.init(id: "library", name: "Library canvas",
                             cards: [.init(slug: "a", title: "A", x: 0, y: 0, w: 274, h: 182, thumb: "a-1.jpg")], total: 1)])
        let data = try WidgetCache.encoder.encode(snap)
        #expect(String(decoding: data, as: UTF8.self).contains("\"2026-12-01\""))
        #expect(try WidgetCache.decoder.decode(WidgetSnapshot.self, from: data) == snap)
    }

    @Test("A big canvas keeps the cards nearest its middle")
    func canvasCap() {
        var cards = (0..<20).map { CanvasDoc.Card(slug: "c\($0)", x: Double($0) * 300, y: 0) }
        cards.append(.init(slug: "far", x: 100_000, y: 100_000))
        let kept = WidgetCacheWriter.nearestCentre(cards, cap: 16)
        #expect(kept.count == 16)
        #expect(!kept.contains { $0.slug == "far" })
    }
}
