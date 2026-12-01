import SwiftUI
import SwiftData

/// Constellation on the calendar's stage (web timegrid.js, prototype option 2): the
/// canvas the calendar shows when you switch to it. Positions here are in calendar
/// world units (cards 200 wide); CanvasStore keeps them in its own (274), so a canvas
/// made on the Mac sits the same on the web.
struct ConstellationCanvas: Equatable {
    /// nil: "This week", laid out loosely and not saved yet.
    var id: String?
    var name: String
    var pos: [String: CGPoint]
    var groups: [CanvasDoc.Group]
    var edited: Bool
    /// Where a saved canvas shows relative to its stored spots (below Stello when it covered the centre).
    var off: CGPoint = .zero
}

/// What saves share (the prototype's Layer 1 kinds): colour, style, looks (colour + style),
/// kind, place, idea. Lines are drawn in the kind's colour.
enum ConKind: String {
    case place, colour, looks, kind, idea, style
    var weight: Double {
        switch self { case .place: 3.0; case .colour: 1.4; case .looks: 1.6; case .kind: 0.8; case .idea: 1.5; case .style: 1.0 }
    }
    var color: Color? {
        switch self {
        case .place: Color(hex: "e8590c"); case .colour: Color(hex: "3b5bdb"); case .looks: nil
        case .kind: Color(hex: "7048e8"); case .idea: Color(hex: "2b8a3e"); case .style: Color(hex: "1098ad")
        }
    }
    var dashed: Bool { self == .looks }
}

struct ConFeature: Hashable {
    let f: String
    let kind: ConKind
    let tag: String
}

/// Features per save and how often each occurs, kept between frames (a reference type,
/// so drawing reads it without touching view state).
@MainActor
final class ConFeatures {
    private var cache: [String: [ConFeature]] = [:]
    private var inv: [String: Int] = [:]
    private var invCount = -1
    private static let skip: Set<String> = ["website", "design", "web", "page", "site", "home", "app", "online", "free", "new", "best"]

    func feats(_ it: Item) -> [ConFeature] {
        if let f = cache[it.slug] { return f }
        let tags = it.tags.sorted { $0.weight > $1.weight }
        func by(_ cat: String, _ w: Double) -> [String] { tags.filter { $0.category == cat && $0.weight >= w }.map { $0.name.lowercased() } }
        var fs: [ConFeature] = []
        let cols = Array(by("color", 0.3).prefix(2)), sty = Array(by("style", 0.5).prefix(3))
        cols.forEach { fs.append(.init(f: "c:" + $0, kind: .colour, tag: $0)) }
        sty.forEach { fs.append(.init(f: "s:" + $0, kind: .style, tag: $0)) }
        if let c = cols.first, let st = sty.first { fs.append(.init(f: "l:\(c)|\(st)", kind: .looks, tag: "\(c), \(st)")) }
        if let fm = by("format", 0.4).first, fm != "website" { fs.append(.init(f: "k:" + fm, kind: .kind, tag: fm)) }
        if let pl = by("location", 0.3).first { fs.append(.init(f: "p:" + pl, kind: .place, tag: pl)) }
        let dom = (it.domain ?? "").split(separator: ".").first.map(String.init) ?? ""
        by("subject", 0.6).filter { !Self.skip.contains($0) && $0 != dom }.prefix(4).forEach { fs.append(.init(f: "i:" + $0, kind: .idea, tag: $0)) }
        cache[it.slug] = fs
        return fs
    }

    func prepare(_ items: [Item]) {
        guard items.count != invCount else { return }
        invCount = items.count
        var m: [String: Int] = [:]
        for it in items { for x in feats(it) { m[x.f, default: 0] += 1 } }
        inv = m
    }

    /// How strongly two saves are related, and the strongest thing they share.
    func rel(_ a: Item, _ b: Item) -> (score: Double, best: ConFeature?) {
        let fb = Set(feats(b).map(\.f)), n = Double(max(1, invCount)), cap = n * 0.5
        var s = 0.0, best: ConFeature?, bw = 0.0
        for x in feats(a) where fb.contains(x.f) {
            let c = Double(inv[x.f] ?? 1); if c > cap { continue }
            let w = x.kind.weight * log(1 + n / c); s += w
            if w > bw { bw = w; best = x }
        }
        return (s, best)
    }

    private var maybeCache: [String: String?] = [:]
    /// One save from the rest of the library that shares the most with a group (web `groupMeta`), cached per group shape.
    func maybe(for g: CanvasDoc.Group, onCanvas: Set<String>, items: [Item]) -> Item? {
        let sig = g.slugs.joined(separator: ",") + "|" + onCanvas.count.description
        if let hit = maybeCache[sig] { return hit.flatMap { s in items.first { $0.slug == s } } }
        var want: [String: Double] = [:]
        let bySlug = Set(g.slugs)
        for it in items where bySlug.contains(it.slug) { for x in feats(it) { want[x.f, default: 0] += x.kind.weight } }
        var best: (Item, Double)?
        for it in items where !onCanvas.contains(it.slug) {
            var sc = 0.0, n = 0
            for x in feats(it) { if let w = want[x.f] { sc += w; n += 1 } }
            if n >= 2, best == nil || sc > best!.1 { best = (it, sc) }
        }
        let pick = best.flatMap { $0.1 >= max(3, Double(g.slugs.count) * 0.35) ? $0.0 : nil }
        maybeCache[sig] = .some(pick?.slug)
        return pick
    }

    func forget() { cache.removeAll(); invCount = -1; maybeCache.removeAll() }
}

enum TimeGridCon {
    static let near: CGFloat = 640
    static let snap: CGFloat = 56
    static func nice(_ t: String) -> String { (t.prefix(1).uppercased() + t.dropFirst()).replacingOccurrences(of: "-", with: " ") }

    /// Seeded, so a canvas lays out the same each time (web `rng`, mulberry32).
    struct RNG {
        var a: UInt32
        mutating func next() -> CGFloat {
            a = a &+ 0x6D2B79F5
            var t = (a ^ (a >> 15)) &* (1 | a)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            return CGFloat((t ^ (t >> 14))) / 4294967296
        }
    }

    /// Loose: on a stretched spiral around Stello, newest closest, with uneven gaps so it
    /// doesn't read as a grid (web `loosePlace`).
    static func loosePlace(_ list: [(slug: String, h: CGFloat)], avoid: [CGRect], seed: UInt32, r0: CGFloat = 140, aspect: CGFloat) -> [String: CGPoint] {
        var rand = RNG(a: seed), placed = avoid, out: [String: CGPoint] = [:]
        let w = TimeGridLayout.column, asp = max(0.6, min(1.6, aspect))
        for it in list {
            let a0 = rand.next() * 6.28
            for t in 0..<4000 {
                let a = a0 + CGFloat(t) * 0.41 + rand.next() * 0.25, r = r0 + CGFloat(t) * 5
                let x = (cos(a) * r * asp - w / 2).rounded(), y = (sin(a) * r - it.h / 2).rounded(), pad = 28 + rand.next() * 70
                let hit = placed.contains { x - pad < $0.maxX && x + w + pad > $0.minX && y - pad < $0.maxY && y + it.h + pad > $0.minY }
                if !hit { placed.append(CGRect(x: x, y: y, width: w, height: it.h)); out[it.slug] = CGPoint(x: x, y: y); break }
            }
        }
        return out
    }
}

extension CanvasStore {
    /// Calendar units per canvas unit.
    static var conScale: CGFloat { TimeGridLayout.column / CanvasMetrics.cardWidth }

    /// The open canvas as Constellation shows it, or nil when it has nothing on it yet.
    func conFromDoc(header: CGRect, height: (String) -> CGFloat?) -> ConstellationCanvas? {
        let k = Self.conScale
        var pos: [String: CGPoint] = [:]
        for c in doc.cards where height(c.slug) != nil { pos[c.slug] = CGPoint(x: c.x * k, y: c.y * k) }
        guard !pos.isEmpty else { return nil }
        let hb = header.insetBy(dx: -40, dy: -40)
        var x0 = CGFloat.infinity, x1 = -CGFloat.infinity, y0 = CGFloat.infinity, covered = false
        for (slug, p) in pos {
            let r = CGRect(x: p.x, y: p.y, width: TimeGridLayout.column, height: height(slug) ?? 200)
            x0 = min(x0, r.minX); x1 = max(x1, r.maxX); y0 = min(y0, r.minY)
            if r.intersects(hb) { covered = true }
        }
        // A saved layout that covers the centre shows below Stello (never stored).
        let off = covered ? CGPoint(x: (-(x0 + x1) / 2).rounded(), y: (hb.maxY + 80 - y0).rounded()) : .zero
        for (slug, p) in pos { pos[slug] = CGPoint(x: p.x + off.x, y: p.y + off.y) }
        return ConstellationCanvas(id: currentID, name: doc.name.isEmpty ? "Untitled canvas" : doc.name, pos: pos, groups: doc.groups, edited: true, off: off)
    }

    /// Writes Constellation's spots (and groups) back to the open canvas, if it is the one shown.
    func conPersist(_ slugs: [String]) {
        guard let c = con, c.id != nil, c.id == currentID else { return }
        let k = Self.conScale
        change { d in
            for slug in slugs {
                guard let p = c.pos[slug] else { d.cards.removeAll { $0.slug == slug }; continue }
                let x = Double(((p.x - c.off.x) / k).rounded()), y = Double(((p.y - c.off.y) / k).rounded())
                if let i = d.cards.firstIndex(where: { $0.slug == slug }) { d.cards[i].x = x; d.cards[i].y = y }
                else { d.cards.append(.init(slug: slug, x: x, y: y)) }
            }
            d.groups = c.groups.filter { $0.slugs.count >= 2 }
        }
    }

    /// Save as: a new canvas named `name` with what Constellation shows, opened.
    func conSaveAs(_ name: String) async {
        guard var c = con else { return }
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        await newCanvas(copy: false)
        let k = Self.conScale
        change { d in
            d.name = n
            d.cards = c.pos.map { .init(slug: $0.key, x: Double((($0.value.x - c.off.x) / k).rounded()), y: Double((($0.value.y - c.off.y) / k).rounded())) }
            d.groups = c.groups.filter { $0.slugs.count >= 2 }
        }
        remember(currentID, n)
        c.id = currentID; c.name = n; c.edited = true
        con = c
        notice = "Saved as “\(n)”"
        await refreshList()
    }
}

extension CanvasStore {
    /// Full view's "Add to canvas" in Constellation: on or off the canvas it shows (web `toggleOnCon`).
    func conToggle(_ item: Item) {
        guard var c = con else { return }
        if c.pos[item.slug] != nil {
            c.pos[item.slug] = nil
            for i in c.groups.indices { c.groups[i].slugs.removeAll { $0 == item.slug } }
            c.groups.removeAll { $0.slugs.count < 2 }
            c.edited = true
            con = c
            conPersist([item.slug])
            notice = "Taken off “\(c.name)”"
        } else {
            let h = TimeGridView.cardHeight(item)
            let header = CGRect(x: -100, y: -100, width: 200, height: 200).insetBy(dx: -40, dy: -40)
            let taken = c.pos.map { CGRect(origin: $0.value, size: CGSize(width: TimeGridLayout.column, height: 200)) }
            c.pos[item.slug] = TimeGridCon.loosePlace([(item.slug, h)], avoid: [header] + taken, seed: 11, aspect: 1.4)[item.slug] ?? CGPoint(x: -100, y: 160)
            c.edited = true
            con = c
            conPersist([item.slug])
            notice = "Added to “\(c.name)”"
        }
    }
}
