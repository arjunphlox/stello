import Testing
import Foundation
import CoreGraphics
@testable import Senapso

@Suite("TimeGridLayout")
struct TimeGridLayoutTests {
    typealias D = TimeGridDates

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        D.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    @Test("ISO weeks: Monday first, late December can belong to the next year")
    func isoWeeks() {
        #expect(D.isoWeek(date(2026, 1, 1)).week == 1)
        #expect(D.isoWeek(date(2024, 12, 30)).year == 2025)
        #expect(D.isoWeek(date(2024, 12, 30)).week == 1)
        #expect(D.weeks(in: 2026) == 53)
        #expect(D.weekday(D.monday(year: 2026, week: 48)) == 1)
    }

    @Test("Home year: one row, the Senapso card on the world origin")
    func homeLayout() {
        let now = date(2026, 11, 29)
        let entries = (0..<5).map { TimeGridLayout.Entry(index: $0, date: date(2026, 11, 20, 8 + $0), height: 100) }
            + [TimeGridLayout.Entry(index: 5, date: date(2026, 3, 2), height: 300)]
        let l = TimeGridLayout(entries: entries, year: 2026, now: now, frameSize: CGSize(width: 1000, height: 700))
        #expect(l.hasSenapso)
        #expect(l.headerRect.midX == 0 && l.headerRect.midY == 0)
        #expect(l.cards.count == 6)
        // Five saves on one day stack newest first, 16pt apart.
        let day = l.cards.filter { D.dayKey($0.date) == D.dayKey(date(2026, 11, 20)) }.sorted { $0.rect.minY < $1.rect.minY }
        #expect(day.count == 5)
        #expect(day.first?.date ?? .distantPast > day.last?.date ?? .distantFuture)
        #expect(day[1].rect.minY - day[0].rect.maxY == TimeGridLayout.gap)
        // Only days with saves (and the Senapso day) get a column.
        #expect(l.groups.filter { $0.kind == .day }.count == 3)
        // One row for the year: March sits left of November, on the same line.
        let march = l.cards.first { $0.index == 5 }!
        #expect(march.rect.maxX < day[0].rect.minX)
        #expect(abs(march.rect.midY - day[2].rect.midY) < 400)
        #expect(l.cards(in: l.bounds).count == 6)
        if let i = l.cardOfItem[5] {
            #expect(l.card(at: CGPoint(x: l.cards[i].rect.midX, y: l.cards[i].rect.midY)) == i)
        }
    }

    @Test("Another year has no Senapso card")
    func otherYear() {
        let l = TimeGridLayout(entries: [.init(index: 0, date: date(2025, 6, 1), height: 120)], year: 2025,
                               now: date(2026, 11, 29), frameSize: CGSize(width: 800, height: 600))
        #expect(!l.hasSenapso)
        #expect(l.cards.count == 1)
    }

    @Test("Jump menu months: newest first, newest save remembered")
    func months() {
        let m = TimeGridMonth.index([("a", date(2026, 11, 2)), ("b", date(2026, 11, 20)), ("c", date(2025, 1, 5))])
        #expect(m.map(\.id) == [202610, 202500])
        #expect(m.first?.slug == "b" && m.first?.count == 2)
    }

    @Test("Saved view: every year that holds its saves, one row each, newest on top, no Senapso card")
    func savedViewYears() {
        let now = date(2026, 11, 29)
        let entries = [
            TimeGridLayout.Entry(index: 0, date: date(2026, 1, 14), height: 100),
            TimeGridLayout.Entry(index: 1, date: date(2025, 6, 4), height: 100),
            TimeGridLayout.Entry(index: 2, date: date(2024, 3, 6), height: 100),
            TimeGridLayout.Entry(index: 3, date: date(2024, 9, 11), height: 100),
        ]
        let l = TimeGridLayout(entries: entries, year: 2026, now: now, frameSize: CGSize(width: 1000, height: 700), allYears: true)
        #expect(!l.hasSenapso)
        #expect(l.cards.count == 4)
        #expect(l.yearRows.map(\.year) == [2026, 2025, 2024])
        let y = { (i: Int) in l.cards.first { $0.index == i }!.rect.minY }
        #expect(y(0) < y(1) && y(1) < y(2))
        #expect(y(2) == y(3))
        // left edges line up
        let x = { (i: Int) in l.cards.first { $0.index == i }!.rect.minX }
        #expect(x(0) == x(1) && x(1) == x(2))
        #expect(l.year(atY: y(1)) == 2025)
    }
}
