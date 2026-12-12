import Foundation
import SwiftData

// Four ways to find saves that Finder can't (doc "Senapso next to Finder", Dec 6 2026):
// colour search, where a save is used, what's new in the folders, and side by side.
// Web twins: app.js (colour filter, Used in card, Compare) and folders.js (`news`).

// MARK: - Colour search

/// A save holds a colour when one of its cover's main colours (`Item.palette`, read from
/// the pixels by `ImageInsights`) is within ΔE 20 of it (CIE76 in Lab): about "clearly
/// the same hue". Same rule as the web's `holdsColour`.
nonisolated enum ColourMatch {
    static let near: Double = 20

    /// `#rgb` or `#rrggbb` → `#rrggbb` lower-cased, else nil.
    static func normalized(_ s: String) -> String? {
        var v = s.trimmingCharacters(in: .whitespaces).lowercased()
        guard v.hasPrefix("#") else { return nil }
        v.removeFirst()
        guard v.count == 3 || v.count == 6, v.allSatisfy(\.isHexDigit) else { return nil }
        if v.count == 3 { v = v.map { "\($0)\($0)" }.joined() }
        return "#" + v
    }

    static func lab(_ hex: String) -> (Double, Double, Double)? {
        guard let h = normalized(hex), let n = UInt32(h.dropFirst(), radix: 16) else { return nil }
        func lin(_ c: UInt32) -> Double {
            let v = Double(c) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let r = lin((n >> 16) & 255), g = lin((n >> 8) & 255), b = lin(n & 255)
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116.0 }
        let x = f((r * 0.4124 + g * 0.3576 + b * 0.1805) / 0.95047)
        let y = f(r * 0.2126 + g * 0.7152 + b * 0.0722)
        let z = f((r * 0.0193 + g * 0.1192 + b * 0.9505) / 1.08883)
        return (116 * y - 16, 500 * (x - y), 200 * (y - z))
    }

    static func holds(_ palette: [String], _ target: (Double, Double, Double)) -> Bool {
        palette.contains { hex in
            guard let l = lab(hex) else { return false }
            let d = (l.0 - target.0) * (l.0 - target.0) + (l.1 - target.1) * (l.1 - target.1) + (l.2 - target.2) * (l.2 - target.2)
            return d.squareRoot() <= near
        }
    }
}

// MARK: - Shared state

/// What the detail view and the search tag row ask of the main screen: a colour or the
/// news to filter by, a view to show, the detail view to close. `MasonryGridView`
/// filters with it; `TimeGridView` closes its detail view when `closeToken` moves.
@MainActor @Observable
final class SaveFinders {
    static let shared = SaveFinders()

    /// `#rrggbb`: only saves whose cover holds this colour.
    var colour: String?
    /// Only these saves ("New · N" in the search tag row). Set with `showNews`, cleared with `clearNews`.
    private(set) var newsIDs: Set<UUID>?
    /// The newest of them first, for the calendar to fly to; bumped with each `showNews`.
    private(set) var newsOrder: [UUID] = []
    private(set) var newsToken = 0
    /// When "New · N" was tapped: taking the filter off marks everything up to then seen.
    private var newsSeenAt: Date?
    /// Bumped to close the open detail view (a colour or a view was picked in it).
    private(set) var closeToken = 0
    /// Side by side: the saves on show (2 to 4), nil when closed.
    var comparing: [Item]?
    static let compareMax = 4

    func findColour(_ hex: String) {
        closeToken &+= 1
        colour = ColourMatch.normalized(hex)
    }

    func showView(_ id: String) {
        closeToken &+= 1
        Task { await CanvasStore.shared.setShow(id) }
    }

    func compare(_ items: [Item]) {
        let list = Array(items.prefix(Self.compareMax))
        guard list.count >= 2 else { return }
        comparing = list
    }

    /// Filter to what arrived or changed in the folders since the last look.
    func showNews(_ ids: [UUID]) {
        guard !ids.isEmpty else { return }
        newsSeenAt = .now
        newsOrder = ids
        newsIDs = Set(ids)
        newsToken &+= 1
    }

    func clearNews() {
        if let t = newsSeenAt { FolderNews.shared.markSeen(at: t) }
        newsSeenAt = nil
        newsIDs = nil
        newsOrder = []
    }

    /// The chip each filter shows as in the top bar.
    static let newsChip = "New"
    var colourChip: String? { colour.map { "Colour \($0)" } }
}

// MARK: - Where a save is used

enum WhereUsed {
    struct Use: Identifiable {
        enum Target { case view(String), note(Item) }
        let id: String
        let name: String
        let target: Target
    }

    /// The canvases and saved views (projects/*.canvas) holding the save, and written notes
    /// whose text holds its link or file name. The notes come from one fetch of items with
    /// no link, read only while the detail view is open.
    @MainActor
    static func uses(of item: Item, context: ModelContext) -> [Use] {
        var out: [Use] = []
        let store = CanvasStore.shared
        for c in store.canvases where store.slugs(of: c.id)?.contains(item.slug) == true {
            out.append(Use(id: "view-" + c.id, name: c.name.isEmpty ? "Untitled canvas" : c.name, target: .view(c.id)))
        }
        var marks: [String] = []
        if let url = item.sourceURL, !url.isEmpty { marks.append(url) }
        if !item.slug.isEmpty { marks += ["[[\(item.slug)]]", "\(item.slug).md"] }
        guard !marks.isEmpty else { return out }
        let me = item.id
        var d = FetchDescriptor<Item>(predicate: #Predicate { $0.sourceURL == nil && $0.bodyMarkdown != nil && $0.id != me })
        d.fetchLimit = 2_000
        for note in (try? context.fetch(d)) ?? [] {
            guard let body = note.bodyMarkdown, marks.contains(where: { body.contains($0) }) else { continue }
            out.append(Use(id: "note-" + note.id.uuidString, name: note.title.isEmpty ? "Note" : note.title, target: .note(note)))
            if out.count >= 24 { break }
        }
        return out
    }
}

// MARK: - New in your folders

/// What arrived in the folders, or was changed there by another app, agent or device, as
/// this device read it (`FolderSourcesRead`). A file Senapso wrote itself, a first read of a
/// folder, and changes only Senapso keeps up (colours, dates) are not news. Kept in
/// UserDefaults, newest 400. Web twin: folders.js `news`.
@MainActor @Observable
final class FolderNews {
    static let shared = FolderNews()
    enum How: String, Codable { case new, changed }
    struct Entry: Codable { var at: Date; var how: How }

    private static let key = "senapso.folderNews"
    private static let seenKey = "senapso.folderNews.seen"
    private static let cap = 400

    private(set) var entries: [UUID: Entry] = [:]
    private(set) var seen: Date

    private init() {
        seen = UserDefaults.standard.object(forKey: Self.seenKey) as? Date ?? .now
        if UserDefaults.standard.object(forKey: Self.seenKey) == nil { UserDefaults.standard.set(seen, forKey: Self.seenKey) }
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let list = try? JSONDecoder().decode([String: Entry].self, from: data) {
            for (k, v) in list { if let id = UUID(uuidString: k) { entries[id] = v } }
        }
    }

    func note(_ id: UUID, _ how: How) {
        let keepNew = entries[id]?.how == .new
        entries[id] = Entry(at: .now, how: keepNew ? .new : how)
        if entries.count > Self.cap {
            for (k, _) in entries.sorted(by: { $0.value.at > $1.value.at }).dropFirst(Self.cap) { entries[k] = nil }
        }
        save()
    }

    /// News since the last look, newest first.
    var unseen: [(id: UUID, entry: Entry)] {
        entries.filter { $0.value.at > seen }.sorted { $0.value.at > $1.value.at }.map { ($0.key, $0.value) }
    }

    func markSeen(at time: Date = .now) {
        seen = max(seen, time)
        UserDefaults.standard.set(seen, forKey: Self.seenKey)
    }

    private func save() {
        let list = Dictionary(uniqueKeysWithValues: entries.map { ($0.key.uuidString, $0.value) })
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
