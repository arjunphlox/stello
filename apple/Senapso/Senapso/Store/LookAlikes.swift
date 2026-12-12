import Accelerate
import Foundation
import Observation
import SwiftData

/// Look-alikes and copies from the picture fingerprints (`LookPrint`, Dec 6 2026). Twin of
/// the web's `src/lib/look-alikes.js`: same likeness, same thresholds, same copy rule.
///
/// Nothing is read until someone asks ("More like this", the details panel, the copies
/// list). Then every fingerprint is read once, off the main thread, and kept; a new batch
/// from the fingerprint pass reads them again only while something is using them.
nonisolated enum LookAlikeRules {
    /// A look-alike is at least this alike (cosine). Measured on Arjun's library: half of
    /// all pictures have their closest match above 0.63; unrelated pictures sit near 0.2.
    static let floor: Float = 0.6
    /// Two saves of the same picture (resized or re-saved too) are at least this alike.
    static let copy: Float = 0.95
    /// A picture shared with this many saves of other links is a site's stock picture
    /// (Google Fonts shows one image for every font), not a copy.
    static let stockLinks = 3

    /// A link to compare: no scheme, no www, no query or fragment, no trailing slash.
    static func link(_ url: String?) -> String {
        guard var s = url?.lowercased().trimmingCharacters(in: .whitespaces), !s.isEmpty else { return "" }
        for p in ["https://", "http://"] where s.hasPrefix(p) { s.removeFirst(p.count) }
        if s.hasPrefix("www.") { s.removeFirst(4) }
        if let i = s.firstIndex(where: { $0 == "#" || $0 == "?" }) { s = String(s[..<i]) }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    struct Entry: Sendable { let id: UUID; let slug: String; let link: String }

    /// Groups of copies (each 2 or more), given every pair at least `copy` alike.
    /// Two saves are copies when they have the same link, or one has none, unless their
    /// picture is a stock picture shared across `stockLinks` other links.
    static func copyGroups(_ entries: [Entry], pairs: [(Int, Int)]) -> [[Int]] {
        var others = [Set<String>](repeating: [], count: entries.count)
        for (i, j) in pairs {
            if !entries[j].link.isEmpty { others[i].insert(entries[j].link) }
            if !entries[i].link.isEmpty { others[j].insert(entries[i].link) }
        }
        var parent = Array(entries.indices)
        func root(_ x: Int) -> Int { var x = x; while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }; return x }
        for (i, j) in pairs {
            let a = entries[i].link, b = entries[j].link
            let sameLink = !a.isEmpty && a == b
            let oneBare = a.isEmpty || b.isEmpty
            let stock = others[i].subtracting([a]).count >= stockLinks || others[j].subtracting([b]).count >= stockLinks
            if sameLink || (oneBare && !stock) { parent[root(i)] = root(j) }
        }
        var groups: [Int: [Int]] = [:]
        for i in entries.indices { groups[root(i), default: []].append(i) }
        return groups.values.filter { $0.count > 1 }.map { $0.sorted() }.sorted { $0[0] < $1[0] }
    }
}

/// Every fingerprint in memory, as one matrix (rows of 768 unit floats).
nonisolated final class LookAlikeMatrix: @unchecked Sendable {
    let entries: [LookAlikeRules.Entry]
    let row: [UUID: Int]
    /// n × 768, row-major.
    let values: [Float]
    static let dim = LookPrint.length

    init(entries: [LookAlikeRules.Entry], values: [Float]) {
        self.entries = entries
        self.values = values
        var row: [UUID: Int] = [:]
        for (i, e) in entries.enumerated() { row[e.id] = i }
        self.row = row
    }

    var count: Int { entries.count }

    /// Every save's likeness to row `i`.
    func likeness(to i: Int) -> [Float] {
        var out = [Float](repeating: 0, count: count)
        values.withUnsafeBufferPointer { m in
            let v = UnsafeBufferPointer(rebasing: m[(i * Self.dim)..<((i + 1) * Self.dim)])
            // out = M · v
            vDSP_mmul(m.baseAddress!, 1, v.baseAddress!, 1, &out, 1, vDSP_Length(count), 1, vDSP_Length(Self.dim))
        }
        return out
    }

    /// Every pair at least `threshold` alike, in blocks of rows so memory stays small.
    func pairs(atLeast threshold: Float) -> [(Int, Int)] {
        let n = count, d = Self.dim
        guard n > 1 else { return [] }
        var transposed = [Float](repeating: 0, count: n * d)
        vDSP_mtrans(values, 1, &transposed, 1, vDSP_Length(d), vDSP_Length(n))
        var found: [(Int, Int)] = []
        let block = 256
        var scores = [Float](repeating: 0, count: block * n)
        for start in stride(from: 0, to: n, by: block) {
            let rows = min(block, n - start)
            values.withUnsafeBufferPointer { m in
                vDSP_mmul(m.baseAddress! + start * d, 1, transposed, 1, &scores, 1, vDSP_Length(rows), vDSP_Length(n), vDSP_Length(d))
            }
            for r in 0..<rows {
                let i = start + r
                let base = r * n
                for j in (i + 1)..<n where scores[base + j] >= threshold { found.append((i, j)) }
            }
        }
        return found
    }
}

@MainActor
@Observable
final class LookAlikes {
    static let shared = LookAlikes()

    /// Read once asked for; nil until then.
    private(set) var matrix: LookAlikeMatrix?
    private(set) var isReading = false
    /// Bumped each time the fingerprints are read again.
    private(set) var version = 0
    private var stale = false
    private var copies: [[UUID]]?
    private var container: ModelContainer?
    private var watching = false

    /// Reads every fingerprint (off the main thread) unless already read and current.
    func prepare(_ container: ModelContainer) async {
        self.container = container
        watch()
        if matrix != nil && !stale { return }
        if isReading {
            while isReading { try? await Task.sleep(for: .milliseconds(50)) }
            return
        }
        isReading = true
        let started = ContinuousClock.now
        let built = await Task.detached(priority: .userInitiated) { Self.read(container) }.value
        matrix = built
        copies = nil
        stale = false
        isReading = false
        version &+= 1
        NSLog("Look-alikes: read %d fingerprints in %@", built.count, "\(ContinuousClock.now - started)")
    }

    private func watch() {
        guard !watching else { return }
        watching = true
        NotificationCenter.default.addObserver(forName: LookAlikePass.didSave, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { LookAlikes.shared.stale = true }
        }
    }

    /// The look-alikes of `id`, most alike first (the save itself left out).
    func similar(to id: UUID, limit: Int, floor: Float = LookAlikeRules.floor) -> [(id: UUID, likeness: Float)] {
        guard let m = matrix, let i = m.row[id] else { return [] }
        let scores = m.likeness(to: i)
        var out: [(UUID, Float)] = []
        for (j, s) in scores.enumerated() where j != i && s >= floor { out.append((m.entries[j].id, s)) }
        out.sort { $0.1 > $1.1 }
        return Array(out.prefix(limit))
    }

    /// The copies of `id` (the save itself left out).
    func copies(of id: UUID) -> [UUID] {
        allCopies().first(where: { $0.contains(id) })?.filter { $0 != id } ?? []
    }

    /// Every group of copies, worked out once per read.
    func allCopies() -> [[UUID]] {
        if let copies { return copies }
        guard let m = matrix else { return [] }
        let groups = LookAlikeRules.copyGroups(m.entries, pairs: m.pairs(atLeast: LookAlikeRules.copy))
        let out = groups.map { $0.map { m.entries[$0].id } }
        copies = out
        return out
    }

    /// How many pictures are saved more than once; nil until worked out (the search row's
    /// Copies pill shows once it is).
    var copyCount: Int? { copies?.count }

    /// Works the copies out off the main thread (comparing every picture takes a moment on a
    /// big library), so opening search never waits on it.
    func countCopies(_ container: ModelContainer) async {
        await prepare(container)
        guard copies == nil, let m = matrix else { return }
        let v = version
        let groups = await Task.detached(priority: .utility) {
            LookAlikeRules.copyGroups(m.entries, pairs: m.pairs(atLeast: LookAlikeRules.copy)).map { $0.map { m.entries[$0].id } }
        }.value
        if version == v, copies == nil { copies = groups }
    }

    /// Every fingerprint, read with its own context so the main thread never waits.
    nonisolated static func read(_ container: ModelContainer) -> LookAlikeMatrix {
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Item>(predicate: #Predicate<Item> { $0.lookPrint != nil })
        descriptor.propertiesToFetch = [\.id, \.slug, \.sourceURL, \.lookPrint]
        let items = (try? context.fetch(descriptor)) ?? []
        var entries: [LookAlikeRules.Entry] = []
        var values: [Float] = []
        entries.reserveCapacity(items.count)
        values.reserveCapacity(items.count * LookPrint.length)
        for item in items {
            guard let text = item.lookPrint, let v = LookPrint.decode(text) else { continue }
            entries.append(.init(id: item.id, slug: item.slug, link: LookAlikeRules.link(item.sourceURL)))
            values.append(contentsOf: v)
        }
        return LookAlikeMatrix(entries: entries, values: values)
    }
}

/// "More like this": the grid shows only a save and its look-alikes, with a removable
/// "Looks like …" chip beside the tag chips (Dec 6 2026).
@MainActor
@Observable
final class LookAlikeFilter {
    static let shared = LookAlikeFilter()
    static let maxShown = 60

    private(set) var targetID: UUID?
    private(set) var title = ""
    /// Every picture saved more than once (the search row's Copies pill), instead of one save's look-alikes.
    private(set) var copiesOn = false
    private(set) var copyGroups = 0
    /// The slugs to show (the save first); nil while the fingerprints are read.
    private(set) var slugs: Set<String>?

    var isOn: Bool { targetID != nil || copiesOn }
    var chip: String? {
        if copiesOn { return copyGroups > 0 ? "Copies · \(copyGroups)" : "Copies" }
        return targetID != nil ? "Looks like “\(Self.short(title))”" : nil
    }

    /// Set when Copies is turned on, so the canvas goes to the newest copy once they're found.
    var jump = false

    /// The search row's Copies pill: on, or off when it is on.
    func toggleCopies(_ container: ModelContainer) {
        if copiesOn { clear(); return }
        jump = true
        showCopies(container)
    }

    /// The search row's Copies pill: the canvas shows every save whose picture is saved more than
    /// once, with a removable "Copies · N" chip (no sheet, Arjun Dec 6 2026). Each save's
    /// detail card says which copy is the better one.
    func showCopies(_ container: ModelContainer) {
        targetID = nil
        title = ""
        copiesOn = true
        slugs = []
        Task {
            await LookAlikes.shared.countCopies(container)
            guard copiesOn, let m = LookAlikes.shared.matrix else { return }
            let groups = LookAlikes.shared.allCopies()
            copyGroups = groups.count
            slugs = Set(groups.flatMap { $0 }.compactMap { m.row[$0].map { m.entries[$0].slug } })
        }
    }

    func show(_ item: Item) {
        guard let container = item.modelContext?.container else { return }
        copiesOn = false
        targetID = item.id
        title = item.title
        slugs = [item.slug]
        let id = item.id, slug = item.slug
        Task {
            await LookAlikes.shared.prepare(container)
            guard targetID == id, let m = LookAlikes.shared.matrix else { return }
            let found = LookAlikes.shared.similar(to: id, limit: Self.maxShown)
            slugs = Set([slug] + found.compactMap { m.row[$0.id].map { m.entries[$0].slug } })
        }
    }

    func clear() {
        jump = false
        copiesOn = false
        copyGroups = 0
        targetID = nil
        title = ""
        slugs = nil
    }

    /// The better of two copies: the bigger picture, then the one with a link, then the
    /// one with more details, then the older one.
    static func better(_ a: Item, _ b: Item) -> Bool {
        let pa = pixels(a), pb = pixels(b)
        if pa != pb { return pa > pb }
        let la = !(a.sourceURL ?? "").isEmpty, lb = !(b.sourceURL ?? "").isEmpty
        if la != lb { return la }
        let da = details(a), db = details(b)
        if da != db { return da > db }
        return a.addedAt < b.addedAt
    }

    private static func pixels(_ item: Item) -> Int {
        guard let img = item.coverImage, let w = img.width, let h = img.height else { return 0 }
        return w * h
    }

    private static func details(_ item: Item) -> Int {
        item.tags.count + (item.snippets?.count ?? 0) + ((item.bodyMarkdown ?? "").isEmpty ? 0 : 3)
    }

    static func short(_ title: String) -> String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count > 28 ? String(t.prefix(27)) + "…" : (t.isEmpty ? "this save" : t)
    }
}
