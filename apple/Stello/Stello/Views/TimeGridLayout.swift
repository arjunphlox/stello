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
/// in timegrid.js): one row for the year, oldest day on the left, one 200pt column per
/// day, each day's saves stacked newest first and centred on the row's line, rows as
/// tall as their busiest day. The Stello card sits in the home week's Thursday.
/// Pure data, so only the cards near the screen are ever built.
nonisolated struct TimeGridLayout {
    static let column: CGFloat = 200
    static let gap: CGFloat = 16
    static let rowGap: CGFloat = 240
    static let emptyHeight: CGFloat = 150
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
    private(set) var groups: [Group] = []
    private(set) var bounds = CGRect.zero
    /// Item index → card index.
    private(set) var cardOfItem: [Int: Int] = [:]
    private var hash: [Int64: [Int32]] = [:]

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

    // MARK: Kind (Dec 1 2026, web `kindLayout`)

    /// A kind's box in the Kind arrangement, for the jump menu and the pill.
    struct Band: Sendable {
        let name: String
        let count: Int
        let x0: CGFloat
        let x1: CGFloat
    }
    private(set) var isKind = false
    private(set) var bands: [Band] = []

    /// The kind's name the pill and boxes show (web `kindName`): a plain link is a Website.
    static func kindName(_ kind: String) -> String {
        let k = kind.isEmpty ? "link" : kind
        return k == "link" ? "Website" : k.prefix(1).uppercased() + String(k.dropFirst())
    }

    /// Kind: one row of kinds side by side, the biggest on the left. Each kind is a box
    /// of month boxes, newest first; a month splits into columns of up to `per` saves.
    init(kinds entries: [(entry: Entry, kind: String)], header: CGSize) {
        typealias D = TimeGridDates
        isKind = true
        self.header = header
        let col = Self.column, gap = Self.gap, wg = Self.weekGap
        var by: [String: [Entry]] = [:]
        for e in entries { by[Self.kindName(e.kind), default: []].append(e.entry) }
        let sorted = by.map { (name: $0.key, list: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.list.count != $1.list.count ? $0.list.count > $1.list.count : $0.name < $1.name }
        var cards: [Card] = [], groups: [Group] = [], bands: [Band] = []
        var x: CGFloat = 0, maxH: CGFloat = 0
        for b in sorted {
            let per = max(3, min(8, Int((Double(b.list.count) / 10).squareRoot().rounded())))
            let bx0 = x
            var mo: (m: Int, y: Int, x0: CGFloat, n: Int, h: CGFloat, start: Date)?
            var colX: CGFloat = 0, colY: CGFloat = 0, colN = 0, started = false
            var bandGroups: [Group] = []
            func closeMonth() {
                guard let m = mo else { return }
                bandGroups.append(Group(kind: .week, x: m.x0, width: x - gap - m.x0, top: 0, bottom: m.h,
                                        text: "\(D.months3[m.m]) \(m.y) • \(m.n)", short: "\(D.months3[m.m]) \(m.y)", start: m.start))
            }
            for e in b.list {
                let m = D.month(e.date), y = D.year(e.date)
                if mo == nil || mo!.m != m || mo!.y != y {
                    if started { x += col + gap }
                    closeMonth()
                    if mo != nil { x += wg - gap }
                    mo = (m, y, x, 0, 0, e.date)
                    colX = x; colY = 0; colN = 0; started = true
                } else if colN >= per {
                    x += col + gap
                    colX = x; colY = 0; colN = 0
                }
                cards.append(Card(index: e.index, rect: CGRect(x: colX, y: colY, width: col, height: e.height), date: e.date))
                colY += e.height + gap; colN += 1
                mo!.n += 1; mo!.h = max(mo!.h, colY - gap); maxH = max(maxH, colY - gap)
            }
            if started { x += col + gap }
            closeMonth()
            let bot = bandGroups.map(\.bottom).max() ?? 0
            groups += bandGroups
            groups.append(Group(kind: .month, x: bx0, width: x - gap - bx0, top: 0, bottom: bot,
                                text: "\(b.name) • \(b.list.count)", short: b.name, start: b.list.first?.date ?? .now))
            bands.append(Band(name: b.name, count: b.list.count, x0: bx0, x1: x - gap))
            x += wg * 4
        }
        // The row is centred on the stage, its top a little above the middle.
        let w = max(0, x - wg * 4), dx = -(w / 2).rounded(), dy = -(min(maxH, 900) / 2).rounded()
        self.cards = cards.map { Card(index: $0.index, rect: $0.rect.offsetBy(dx: dx, dy: dy), date: $0.date) }
        self.groups = groups.map { Group(kind: $0.kind, x: $0.x + dx, width: $0.width, top: $0.top + dy, bottom: $0.bottom + dy, text: $0.text, short: $0.short, start: $0.start) }
        self.bands = bands.map { Band(name: $0.name, count: $0.count, x0: $0.x0 + dx, x1: $0.x1 + dx) }
        let row = CGRect(x: dx, y: dy, width: w, height: maxH)
        members = cards.isEmpty ? CGRect(x: -header.width / 2, y: -header.height / 2, width: header.width, height: header.height) : row
        bounds = members
        var byItem: [Int: Int] = [:]
        for (i, c) in self.cards.enumerated() { byItem[c.index] = i }
        cardOfItem = byItem
        hash = Self.buildHash(self.cards.map(\.rect))
    }

    /// The kind box at a world x (the nearest one), for the pill.
    func band(at x: CGFloat) -> Band? {
        bands.min { abs(($0.x0 + $0.x1) / 2 - x) - ($0.x1 - $0.x0) / 2 < abs(($1.x0 + $1.x1) / 2 - x) - ($1.x1 - $1.x0) / 2 }
    }

    /// `frameSize`: the inside of the screen frame, so the Stello card has its shape.
    init(entries: [Entry], year: Int, now: Date, frameSize: CGSize) {
        typealias D = TimeGridDates
        let col = Self.column, gap = Self.gap
        self.year = year
        let home = D.homeWeek(now)
        let isHome = year == home.year
        let hw = col
        let hh = hw * max(0.3, frameSize.height / max(1, frameSize.width))   // not rounded: it fills its box exactly
        header = CGSize(width: hw, height: hh)

        var byDay: [Int: [Entry]] = [:]
        for e in entries { byDay[D.dayKey(e.date), default: []].append(e) }
        for k in Array(byDay.keys) { byDay[k]?.sort { $0.date > $1.date } }
        func stackHeight(_ l: ArraySlice<Entry>) -> CGFloat {
            l.reduce(0) { $0 + $1.height } + gap * CGFloat(max(0, l.count - 1))
        }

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
        struct Week { let w: Int; let mon: Date; let sun: Date; var x0: CGFloat; var x1: CGFloat; let c0: Int; let c1: Int }
        struct Row { var cols: [Col] = []; var weeks: [Week] = []; var width: CGFloat = 0; var up: CGFloat = 0; var down: CGFloat = 0; var y: CGFloat = 0 }

        // One row for the whole year (Arjun, Dec 1 2026, web), so it reads left to right
        // like a timeline. Only days with saves get a column; empty days and weeks take
        // no room. The Stello day (this week's Thursday) keeps its column.
        var rows = [Row()]
        var xs: [CGFloat] = [0]
        var cur: [(w: Int, mon: Date, x0: CGFloat, c0: Int)?] = [nil]
        var stello: (r: Int, c: Int)?
        func closeWeek(_ r: Int) {
            guard let k = cur[r] else { return }
            rows[r].weeks.append(Week(w: k.w, mon: k.mon, sun: D.add(days: 6, to: k.mon), x0: k.x0, x1: xs[r] - gap, c0: k.c0, c1: rows[r].cols.count))
            xs[r] += Self.weekGap - gap   // room for each week's box
            cur[r] = nil
        }
        let n = D.weeks(in: year)
        for w in 1...max(1, n) {
            let mon = D.monday(year: year, week: w)
            for d in 0..<7 {
                let day = D.add(days: d, to: mon)
                let list = byDay[D.dayKey(day)] ?? []
                let isStelloDay = isHome && w == home.week && d == 3
                guard !list.isEmpty || isStelloDay else { continue }
                let r = 0
                if let k = cur[r], k.w != w { closeWeek(r) }
                if cur[r] == nil { cur[r] = (w, mon, xs[r], rows[r].cols.count) }
                if let k = cur[r], rows[r].cols.count > k.c0, let prev = rows[r].cols.last, D.month(prev.day) != D.month(day) { xs[r] += Self.weekGap - gap }   // a new month mid-week: room for both months' boxes
                var cl = Col(x: xs[r], width: col, day: day, list: list, height: list.isEmpty ? 0 : stackHeight(list[...]))
                if isStelloDay { cl.stello = true; stello = (r, rows[r].cols.count) }
                rows[r].cols.append(cl)
                xs[r] += col + gap
            }
        }
        for r in rows.indices { closeWeek(r); rows[r].width = max(0, xs[r] - Self.weekGap) }
        let rc = 0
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

        var cards: [Card] = [], groups: [Group] = []
        var minX = CGFloat.infinity, maxX = -CGFloat.infinity, minY = CGFloat.infinity, maxY = -CGFloat.infinity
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
                } else {
                    put(cl.list[...], from: top)
                }
                let label = "\(D.days[D.weekday(cl.day)]) \(D.day(cl.day))" + (cl.list.isEmpty ? "" : " · \(cl.list.count)")
                groups.append(Group(kind: .day, x: cl.x, width: cl.width, top: top, bottom: bot, text: label, short: label, start: cl.day))
                minX = min(minX, cl.x); maxX = max(maxX, cl.x + cl.width)
                minY = min(minY, top); maxY = max(maxY, bot)
            }
            for wk in row.weeks {
                let top = tops[wk.c0..<wk.c1].min() ?? 0
                let bot = bots[wk.c0..<wk.c1].max() ?? 0
                let m0 = D.months3[D.month(wk.mon)], m1 = D.months3[D.month(wk.sun)]
                let range = m0 == m1
                    ? "\(m0) \(D.day(wk.mon))–\(D.day(wk.sun))"
                    : "\(m0) \(D.day(wk.mon)) – \(m1) \(D.day(wk.sun))"
                groups.append(Group(kind: .week, x: wk.x0, width: wk.x1 - wk.x0, top: top, bottom: bot,
                                    text: "\(range) • Week \(wk.w)", short: range, start: wk.mon))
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
        self.groups = groups
        bounds = minX.isFinite ? CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY) : .zero
        var byItem: [Int: Int] = [:]
        for (i, c) in cards.enumerated() { byItem[c.index] = i }
        cardOfItem = byItem
        hash = Self.buildHash(cards.map(\.rect))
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
