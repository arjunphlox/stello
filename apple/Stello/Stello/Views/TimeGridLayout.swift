import CoreGraphics
import Foundation

/// The calendar's dates: ISO weeks (Monday first), in the device's time zone.
/// Same rules as the web (`timegrid.js`): the home week is last week, so the
/// Stello card sits in a week that already has saves.
nonisolated enum TimeGridDates {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = .current
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }()
    static let months = ["January", "February", "March", "April", "May", "June", "July",
                         "August", "September", "October", "November", "December"]
    static let months3 = months.map { String($0.prefix(3)) }
    static let days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    static func isoWeek(_ d: Date) -> (year: Int, week: Int) {
        let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
        return (c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    static func monday(year: Int, week: Int) -> Date {
        calendar.date(from: DateComponents(weekday: 2, weekOfYear: week, yearForWeekOfYear: year)) ?? .distantPast
    }

    static func weeks(in year: Int) -> Int {
        guard let d = calendar.date(from: DateComponents(year: year, month: 12, day: 28)) else { return 52 }
        return isoWeek(d).week
    }

    static func homeWeek(_ now: Date = .now) -> (year: Int, week: Int) {
        isoWeek(calendar.date(byAdding: .day, value: -7, to: now) ?? now)
    }

    static func dayKey(_ d: Date) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    static func add(days: Int, to d: Date) -> Date { calendar.date(byAdding: .day, value: days, to: d) ?? d }
    static func year(_ d: Date) -> Int { calendar.component(.year, from: d) }
    /// 0-based month.
    static func month(_ d: Date) -> Int { calendar.component(.month, from: d) - 1 }
    static func day(_ d: Date) -> Int { calendar.component(.day, from: d) }
    /// 0 = Sunday.
    static func weekday(_ d: Date) -> Int { calendar.component(.weekday, from: d) - 1 }
}

/// One year of saves laid out as the "Time grid – option 2" calendar (web `layout()`
/// in timegrid.js): seven rows of ISO weeks (newest row on top), one 200pt column per
/// day, each day's saves stacked newest first and centred on the row's line, rows as
/// tall as their busiest day. The Stello card sits in the home week's Thursday.
/// Pure data, so only the cards near the screen are ever built.
nonisolated struct TimeGridLayout {
    static let column: CGFloat = 200
    static let gap: CGFloat = 16
    static let rowGap: CGFloat = 240
    static let emptyHeight: CGFloat = 150
    /// An empty day's slot: just room for its dot.
    static let dotWidth: CGFloat = 24
    static let weekGap: CGFloat = 48
    static let cell: CGFloat = 800

    struct Entry: Sendable {
        /// Index into the caller's item array.
        let index: Int
        let date: Date
        let height: CGFloat
    }

    struct Card {
        let index: Int
        let rect: CGRect
        let date: Date
    }

    struct Empty {
        let rect: CGRect
        let future: Bool
        var day: Date = .distantPast
    }

    enum Kind { case day, week, month }

    struct Group {
        let kind: Kind
        let x: CGFloat
        let width: CGFloat
        let top: CGFloat
        let bottom: CGFloat
        /// "Mon 3 · 4", "Nov 3–9 • Week 45", "November".
        let text: String
        /// For the edge dots: "Nov 3–9", "November".
        let short: String
        /// First day it covers.
        let start: Date
    }

    private(set) var year = 0
    private(set) var hasStello = false
    private(set) var header = CGSize(width: column, height: column)
    private(set) var cards: [Card] = []
    private(set) var empties: [Empty] = []
    private(set) var groups: [Group] = []
    private(set) var bounds = CGRect.zero
    /// Item index → card index.
    private(set) var cardOfItem: [Int: Int] = [:]
    private var hash: [Int64: [Int32]] = [:]
    private var emptyHash: [Int64: [Int32]] = [:]

    /// The Stello card, centred on the world origin.
    var headerRect: CGRect {
        CGRect(x: -header.width / 2, y: -header.height / 2, width: header.width, height: header.height)
    }

    init() {}

    /// Constellation (prototype): the canvas on the calendar's stage. The Stello card
    /// stays at the origin; each save sits where the canvas puts it. `ghost` marks the
    /// faint search matches that aren't on the canvas.
    private(set) var isConstellation = false
    /// The canvas's own extent (cards and Stello); `bounds` adds room to pan around it.
    private(set) var members = CGRect.zero
    private(set) var ghosts: Set<Int> = []

    init(constellation placed: [(index: Int, rect: CGRect, date: Date, ghost: Bool)], header: CGSize) {
        isConstellation = true
        hasStello = true
        self.header = header
        var box = CGRect(x: -header.width / 2, y: -header.height / 2, width: header.width, height: header.height)
        var cards: [Card] = [], g: Set<Int> = []
        for p in placed {
            if p.ghost { g.insert(cards.count) } else { box = box.union(p.rect) }
            cards.append(Card(index: p.index, rect: p.rect, date: p.date))
        }
        var all = box
        for c in cards { all = all.union(c.rect) }
        self.cards = cards
        ghosts = g
        members = box
        bounds = all.insetBy(dx: -1200, dy: -1200)
        var byItem: [Int: Int] = [:]
        for (i, c) in cards.enumerated() { byItem[c.index] = i }
        cardOfItem = byItem
        hash = Self.buildHash(cards.map(\.rect))
    }

    /// A dragged card's new spot (Constellation).
    mutating func move(card i: Int, to origin: CGPoint) {
        guard cards.indices.contains(i) else { return }
        let c = cards[i]
        cards[i] = Card(index: c.index, rect: CGRect(origin: origin, size: c.rect.size), date: c.date)
    }
    mutating func rehash() { hash = Self.buildHash(cards.map(\.rect)) }

    /// `frameSize`: the inside of the screen frame, so the Stello card has its shape.
    init(entries: [Entry], year: Int, now: Date, frameSize: CGSize) {
        typealias D = TimeGridDates
        let col = Self.column, gap = Self.gap
        self.year = year
        let home = D.homeWeek(now)
        let isHome = year == home.year
        let hw = col
        let hh = (hw * max(0.3, frameSize.height / max(1, frameSize.width))).rounded()
        header = CGSize(width: hw, height: hh)

        var byDay: [Int: [Entry]] = [:]
        for e in entries { byDay[D.dayKey(e.date), default: []].append(e) }
        for k in Array(byDay.keys) { byDay[k]?.sort { $0.date > $1.date } }
        func stackHeight(_ l: ArraySlice<Entry>) -> CGFloat {
            l.reduce(0) { $0 + $1.height } + gap * CGFloat(max(0, l.count - 1))
        }

        let n = D.weeks(in: year)
        let spec = [(46, n), (38, 45), (31, 37), (23, 30), (16, 22), (8, 15), (1, 7)]
        let rc = isHome ? (spec.firstIndex { home.week >= $0.0 && home.week <= $0.1 } ?? 0) : 3

        struct Col {
            var x: CGFloat
            var width: CGFloat
            let day: Date
            let list: [Entry]
            let height: CGFloat
            var stello = false
            var above: ArraySlice<Entry> = []
            var below: ArraySlice<Entry> = []
            var up: CGFloat = 0
            var down: CGFloat = 0
        }
        struct Week { let w: Int; let mon: Date; let sun: Date; var x0: CGFloat; var x1: CGFloat; let c0: Int }
        struct Row { var cols: [Col] = []; var weeks: [Week] = []; var width: CGFloat = 0; var up: CGFloat = 0; var down: CGFloat = 0; var y: CGFloat = 0 }

        var rows: [Row] = []
        for (a, b) in spec {
            var row = Row()
            var x: CGFloat = 0
            if a <= b {
                for w in a...b {
                    let mon = D.monday(year: year, week: w), x0 = x
                    for d in 0..<7 {
                        let day = D.add(days: d, to: mon)
                        if d > 0 && D.day(day) == 1 { x += Self.weekGap - gap }   // a new month mid-week: room for both months' boxes
                        let list = byDay[D.dayKey(day)] ?? []
                        // A day with no saves is only its dot: no column, no label (web). The Stello day keeps its column.
                        let full = !list.isEmpty || (isHome && w == home.week && d == 3)
                        let cw = full ? col : Self.dotWidth
                        row.cols.append(Col(x: x, width: cw, day: day, list: list,
                                            height: list.isEmpty ? Self.dotWidth : stackHeight(list[...])))
                        x += cw + (d < 6 ? gap : 0)
                    }
                    row.weeks.append(Week(w: w, mon: mon, sun: D.add(days: 6, to: mon), x0: x0, x1: x, c0: row.cols.count - 7))
                    x += Self.weekGap   // room for each week's box
                }
            }
            row.width = max(0, x - Self.weekGap)
            rows.append(row)
        }

        var stello: (r: Int, c: Int)?
        if isHome, let wk = rows[rc].weeks.first(where: { $0.w == home.week }) {
            stello = (rc, wk.c0 + 3)
            rows[rc].cols[wk.c0 + 3].stello = true
        }
        hasStello = stello != nil

        // Horizontal: the Stello column (or each row's middle) on x = 0.
        for r in rows.indices {
            let dx: CGFloat
            if let stello, stello.r == r { dx = -(rows[r].cols[stello.c].x + rows[r].cols[stello.c].width / 2) } else { dx = -rows[r].width / 2 }
            for c in rows[r].cols.indices { rows[r].cols[c].x += dx }
            for w in rows[r].weeks.indices { rows[r].weeks[w].x0 += dx; rows[r].weeks[w].x1 += dx }
        }

        // Vertical: each column centred on its row's line; a row is as tall as its busiest day.
        for r in rows.indices {
            var up: CGFloat = 0, down: CGFloat = 0
            for c in rows[r].cols.indices {
                var cl = rows[r].cols[c]
                if cl.stello {
                    let half = (cl.list.count + 1) / 2
                    cl.above = cl.list[..<half]
                    cl.below = cl.list[half...]
                    let ha = cl.above.isEmpty ? 0 : stackHeight(cl.above) + gap
                    let hb = cl.below.isEmpty ? 0 : stackHeight(cl.below) + gap
                    cl.up = hh / 2 + ha
                    cl.down = hh / 2 + hb
                } else {
                    cl.up = cl.height / 2
                    cl.down = cl.height / 2
                }
                up = max(up, cl.up)
                down = max(down, cl.down)
                rows[r].cols[c] = cl
            }
            rows[r].up = up
            rows[r].down = down
        }
        rows[rc].y = 0
        for r in stride(from: rc - 1, through: 0, by: -1) {
            rows[r].y = rows[r + 1].y - rows[r + 1].up - Self.rowGap - rows[r].down
        }
        for r in stride(from: rc + 1, to: rows.count, by: 1) {
            rows[r].y = rows[r - 1].y + rows[r - 1].down + Self.rowGap + rows[r].up
        }

        var cards: [Card] = [], empties: [Empty] = [], groups: [Group] = []
        var minX = CGFloat.infinity, maxX = -CGFloat.infinity, minY = CGFloat.infinity, maxY = -CGFloat.infinity
        let thisWeek = D.isoWeek(now)
        for row in rows {
            var tops: [CGFloat] = [], bots: [CGFloat] = []
            for cl in row.cols {
                let top = row.y - cl.up, bot = row.y + cl.down
                tops.append(top); bots.append(bot)
                func put(_ l: ArraySlice<Entry>, from y0: CGFloat) {
                    var y = y0
                    for e in l {
                        cards.append(Card(index: e.index, rect: CGRect(x: cl.x, y: y, width: col, height: e.height), date: e.date))
                        y += e.height + gap
                    }
                }
                if cl.stello {
                    put(cl.above, from: top)
                    put(cl.below, from: row.y + hh / 2 + gap)
                } else if !cl.list.isEmpty {
                    put(cl.list[...], from: top)
                } else {
                    empties.append(Empty(rect: CGRect(x: cl.x, y: top, width: cl.width, height: cl.height), future: cl.day > now, day: cl.day))
                }
                if !cl.list.isEmpty || cl.stello {
                    let label = "\(D.days[D.weekday(cl.day)]) \(D.day(cl.day))" + (cl.list.isEmpty ? "" : " · \(cl.list.count)")
                    groups.append(Group(kind: .day, x: cl.x, width: cl.width, top: top, bottom: bot, text: label, short: label, start: cl.day))
                }
                minX = min(minX, cl.x); maxX = max(maxX, cl.x + cl.width)
                minY = min(minY, top); maxY = max(maxY, bot)
            }
            for wk in row.weeks {
                // a week with no saves: only its dots, no label or box
                guard row.cols[wk.c0..<(wk.c0 + 7)].contains(where: { !$0.list.isEmpty || $0.stello }) else { continue }
                let top = tops[wk.c0..<(wk.c0 + 7)].min() ?? 0
                let bot = bots[wk.c0..<(wk.c0 + 7)].max() ?? 0
                let m0 = D.months3[D.month(wk.mon)], m1 = D.months3[D.month(wk.sun)]
                let range = m0 == m1
                    ? "\(m0) \(D.day(wk.mon))–\(D.day(wk.sun))"
                    : "\(m0) \(D.day(wk.mon)) – \(m1) \(D.day(wk.sun))"
                let current = thisWeek.year == year && wk.w == thisWeek.week ? " • this week" : ""
                groups.append(Group(kind: .week, x: wk.x0, width: wk.x1 - wk.x0, top: top, bottom: bot,
                                    text: "\(range) • Week \(wk.w)\(current)", short: range, start: wk.mon))
            }
            var run: (m: Int, x0: CGFloat, x1: CGFloat, top: CGFloat, bot: CGFloat, start: Date)?
            var runHasSaves = false
            func close() {
                if let r = run, runHasSaves {
                    groups.append(Group(kind: .month, x: r.x0, width: r.x1 - r.x0, top: r.top, bottom: r.bot,
                                        text: D.months[r.m], short: D.months[r.m], start: r.start))
                }
                run = nil
            }
            for (i, cl) in row.cols.enumerated() {
                let m = D.month(cl.day)
                let has = !cl.list.isEmpty || cl.stello
                if let r = run, r.m == m {
                    run = (m, r.x0, cl.x + cl.width, min(r.top, tops[i]), max(r.bot, bots[i]), r.start)
                    runHasSaves = runHasSaves || has
                } else {
                    close()
                    run = (m, cl.x, cl.x + cl.width, tops[i], bots[i], cl.day)
                    runHasSaves = has
                }
            }
            close()
        }
        if stello != nil {
            minY = min(minY, -hh / 2); maxY = max(maxY, hh / 2)
        }

        self.cards = cards
        self.empties = empties
        self.groups = groups
        bounds = minX.isFinite ? CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY) : .zero
        var byItem: [Int: Int] = [:]
        for (i, c) in cards.enumerated() { byItem[c.index] = i }
        cardOfItem = byItem
        hash = Self.buildHash(cards.map(\.rect))
        emptyHash = Self.buildHash(empties.map(\.rect))
    }

    private static func key(_ gx: Int, _ gy: Int) -> Int64 {
        Int64(gx) << 32 | Int64(UInt32(bitPattern: Int32(truncatingIfNeeded: gy)))
    }

    private static func buildHash(_ rects: [CGRect]) -> [Int64: [Int32]] {
        var h: [Int64: [Int32]] = [:]
        for (i, r) in rects.enumerated() {
            for gx in Int(floor(r.minX / cell))...Int(floor(r.maxX / cell)) {
                for gy in Int(floor(r.minY / cell))...Int(floor(r.maxY / cell)) {
                    h[key(gx, gy), default: []].append(Int32(i))
                }
            }
        }
        return h
    }

    private func query(_ h: [Int64: [Int32]], _ r: CGRect, _ rectOf: (Int) -> CGRect) -> [Int] {
        let q = r.intersection(bounds.insetBy(dx: -1, dy: -1))
        guard !q.isNull, !q.isEmpty else { return [] }
        var seen = Set<Int32>(), out: [Int] = []
        for gx in Int(floor(q.minX / Self.cell))...Int(floor(q.maxX / Self.cell)) {
            for gy in Int(floor(q.minY / Self.cell))...Int(floor(q.maxY / Self.cell)) {
                guard let a = h[Self.key(gx, gy)] else { continue }
                for i in a where seen.insert(i).inserted {
                    if rectOf(Int(i)).intersects(q) { out.append(Int(i)) }
                }
            }
        }
        return out.sorted()
    }

    /// Cards touching `r` (world), in layout order.
    func cards(in r: CGRect) -> [Int] { query(hash, r) { cards[$0].rect } }

    /// Empty days touching `r` (world).
    func empties(in r: CGRect) -> [Int] { query(emptyHash, r) { empties[$0].rect } }

    /// The card under a world point.
    func card(at p: CGPoint) -> Int? {
        cards(in: CGRect(x: p.x - 1, y: p.y - 1, width: 2, height: 2)).first { cards[$0].rect.contains(p) }
    }

    // MARK: - The label's words

    /// Fuzzy words for what fills the middle 60% of the screen (web `phrase()`).
    /// `toScreen` maps a world rect to the screen; `world` is the middle 60% in world space.
    func phrase(screen: CGSize, world: CGRect, toScreen: (CGRect) -> CGRect,
                coarse: Bool, now: Date) -> (main: String, week: String)? {
        typealias D = TimeGridDates
        let vx0 = screen.width * 0.2, vx1 = screen.width * 0.8
        let vy0 = screen.height * 0.2, vy1 = screen.height * 0.8
        func area(_ r: CGRect) -> CGFloat {
            let s = toScreen(r)
            return max(0, min(s.maxX, vx1) - max(s.minX, vx0)) * max(0, min(s.maxY, vy1) - max(s.minY, vy0))
        }
        let total = (vx1 - vx0) * (vy1 - vy0)
        let headerArea = hasStello ? area(headerRect) : 0
        var ws: [(age: Double, a: CGFloat, d: Date)] = []
        var sum: CGFloat = 0
        for i in cards(in: world) {
            let c = cards[i], a = area(c.rect)
            if a > 0 { ws.append((now.timeIntervalSince(c.date) / 86_400, a, c.date)); sum += a }
        }
        if headerArea > total * 0.3 || (sum == 0 && headerArea > 0) { return ("recent", "") }
        guard sum > 0 else { return nil }
        ws.sort { $0.age < $1.age }
        func pct(_ p: CGFloat) -> (age: Double, a: CGFloat, d: Date) {
            var acc: CGFloat = 0
            for w in ws { acc += w.a; if acc >= sum * p { return w } }
            return ws[ws.count - 1]
        }
        let lo = pct(0.2), hi = pct(0.8), md = pct(0.5)
        let newest = lo.d, oldest = hi.d, med = md.d, span = hi.age - lo.age
        let thisYear = D.year(now)
        func notThisYear(_ d: Date) -> Bool { D.year(d) != thisYear }
        func month(_ d: Date, _ withYear: Bool) -> String { D.months[D.month(d)] + (withYear ? " \(D.year(d))" : "") }
        func part(_ d: Date) -> String { D.day(d) <= 10 ? "early" : D.day(d) <= 20 ? "mid" : "late" }
        var main: String, week = ""
        if !coarse && lo.age < 3 && hi.age <= 14 {
            let n = [3, 5, 7, 10, 14].first { Double($0) >= hi.age } ?? 14
            main = hi.age < 1.5 ? "today"
                : n == 7 && hi.age <= Double(D.weekday(now) + 1) ? "this week" : "last \(n) days"
        } else if !coarse && span <= 12 {
            main = D.month(oldest) == D.month(newest)
                ? "\(part(med)) \(month(med, notThisYear(med)))"
                : "late \(D.months3[D.month(oldest)]) – early \(D.months3[D.month(newest)])" + (notThisYear(newest) ? " \(D.year(newest))" : "")
            week = "W\(D.isoWeek(med).week)"
        } else if span <= 40 && D.month(oldest) == D.month(newest) && D.year(oldest) == D.year(newest) {
            main = month(med, notThisYear(med))
        } else if span <= 130 {
            main = D.year(oldest) == D.year(newest)
                ? "\(D.months[D.month(oldest)]) – \(month(newest, notThisYear(newest)))"
                : "\(month(oldest, true)) – \(month(newest, true))"
        } else {
            let ya = D.year(oldest), yb = D.year(newest)
            main = ya == yb ? (ya == thisYear ? "earlier this year" : String(ya))
                : (yb - ya == 1 ? "late \(ya) – early \(yb)" : "\(ya) – \(yb)")
        }
        return (main, week)
    }
}

/// A month in the jump menu: how many saves, and the newest one to fly to.
nonisolated struct TimeGridMonth: Identifiable, Sendable, Equatable {
    let year: Int
    /// 0-based.
    let month: Int
    var count: Int
    var newest: Date
    var slug: String
    var id: Int { year * 100 + month }

    /// Calendar months, newest first (web `yearsWithItems()`).
    static func index(_ saves: [(slug: String, date: Date)]) -> [TimeGridMonth] {
        var m: [Int: TimeGridMonth] = [:]
        for s in saves {
            let y = TimeGridDates.year(s.date), mo = TimeGridDates.month(s.date), k = y * 100 + mo
            if var g = m[k] {
                g.count += 1
                if s.date > g.newest { g.newest = s.date; g.slug = s.slug }
                m[k] = g
            } else {
                m[k] = TimeGridMonth(year: y, month: mo, count: 1, newest: s.date, slug: s.slug)
            }
        }
        return m.values.sorted { $0.id > $1.id }
    }
}
