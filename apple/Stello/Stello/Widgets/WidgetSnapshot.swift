import Foundation

/// What the Home Screen and desktop widgets show, written by the app into the App Group
/// (`Widgets/widgets.json` + `Widgets/thumbs/*.jpg`) and read by the StelloWidgets
/// extension. It is a cache of what the app shows from your folders, never a source of
/// truth: delete it and the app writes it again. Plain JSON, so any script can read it.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    static let version = 1

    struct Entry: Codable, Equatable, Sendable {
        var slug: String
        var title: String
        var domain: String?
        var kind: String
        var addedAt: Date
        /// File name in `thumbs/`, nil when the item has no picture.
        var thumb: String?
        /// Width over height of the thumbnail, 0 when there is none.
        var aspect: Double
    }

    struct Day: Codable, Equatable, Sendable {
        /// Saves from this day in earlier years, already picked and ordered.
        var entries: [Entry]
        /// No save fell on the exact day, so these are from up to 3 days either side.
        var near: Bool
    }

    struct Canvas: Codable, Equatable, Sendable {
        struct Card: Codable, Equatable, Sendable {
            var slug: String
            var title: String
            var x: Double
            var y: Double
            var w: Double
            var h: Double
            var thumb: String?
        }
        var id: String
        var name: String
        var cards: [Card]
        /// Cards on the canvas in all (the widget shows up to `WidgetCache.canvasCardCap`).
        var total: Int
    }

    var version: Int = Self.version
    var generatedAt: Date
    /// Keyed by `WidgetCache.dayKey` ("2026-12-01"), today and the next two weeks.
    var days: [String: Day]
    /// The open canvas first, then the rest in the canvas menu's order.
    var canvases: [Canvas]
}

/// Paths, keys and links shared by the app and the widget extension.
nonisolated enum WidgetCache {
    static let groupID = "group.com.arjunphlox.Stello"
    /// The days ahead the app picks for, so the widget keeps turning over while the app is closed.
    static let daysAhead = 14
    static let perDay = 8
    static let canvasCardCap = 16
    static let thumbPixels = 360

    static let onThisDayKind = "StelloOnThisDay"
    static let canvasKind = "StelloPinnedCanvas"

    static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appending(path: "Widgets", directoryHint: .isDirectory)
    }
    static var snapshotURL: URL? { folder?.appending(path: "widgets.json") }
    static var thumbsFolder: URL? { folder?.appending(path: "thumbs", directoryHint: .isDirectory) }

    static func read() -> WidgetSnapshot? {
        guard let url = snapshotURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    static func thumbURL(_ name: String) -> URL? { thumbsFolder?.appending(path: name) }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return e
    }()
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func dayKey(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: Links the widgets open

    static func itemLink(_ slug: String) -> URL {
        var c = URLComponents()
        c.scheme = "stello"; c.host = "item"; c.path = "/" + slug
        return c.url ?? URL(string: "stello://open")!
    }

    static func canvasLink(_ id: String) -> URL {
        var c = URLComponents()
        c.scheme = "stello"; c.host = "canvas"; c.path = "/" + id
        return c.url ?? URL(string: "stello://open")!
    }

    enum Link: Equatable { case item(String), canvas(String) }

    static func parse(_ url: URL) -> Link? {
        guard url.scheme == "stello" else { return nil }
        let rest = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !rest.isEmpty else { return nil }
        switch url.host {
        case "item": return .item(rest)
        case "canvas": return .canvas(rest)
        default: return nil
        }
    }
}

/// Which saves "On this day" shows. Pure, so tests can pin it down.
nonisolated enum OnThisDay {
    struct Candidate: Equatable, Sendable {
        var slug: String
        var addedAt: Date
        var hasCover: Bool
    }

    /// Saves from `day`'s month and day in earlier years: every year once before any
    /// year twice (newest year first), pictures before plain ones within a year. A save
    /// from Feb 29 shows on Feb 28 in other years. When nothing falls on the exact day,
    /// saves from up to 3 days either side, nearest first (`near` is true).
    static func pick(_ all: [Candidate], day: Date, limit: Int = WidgetCache.perDay,
                     calendar: Calendar = .current) -> (slugs: [String], near: Bool) {
        let target = calendar.dateComponents([.year, .month, .day], from: day)
        guard let year = target.year, let month = target.month, let dom = target.day else { return ([], false) }
        let leap = isLeap(year)
        var exact: [(Candidate, Int)] = []
        var near: [(Candidate, Int, Int)] = []   // candidate, year, distance in days
        for c in all {
            let d = calendar.dateComponents([.year, .month, .day], from: c.addedAt)
            guard let y = d.year, y < year, let m = d.month, var dd = d.day else { continue }
            if m == 2 && dd == 29 && !leap { dd = 28 }
            if m == month && dd == dom {
                exact.append((c, y))
            } else {
                // The same month and day placed in this year, last year and next year, so
                // Dec 31 sits one day from Jan 1.
                let start = calendar.startOfDay(for: day)
                let distance = [year - 1, year, year + 1].compactMap { yy -> Int? in
                    guard let moved = calendar.date(from: DateComponents(year: yy, month: m, day: dd)) else { return nil }
                    return calendar.dateComponents([.day], from: start, to: moved).day.map(abs)
                }.min()
                if let distance, distance <= 3 { near.append((c, y, distance)) }
            }
        }
        if !exact.isEmpty { return (spread(exact, limit: limit), false) }
        guard !near.isEmpty else { return ([], false) }
        let byDistance = near.sorted { a, b in
            if a.2 != b.2 { return a.2 < b.2 }
            if a.1 != b.1 { return a.1 > b.1 }
            if a.0.hasCover != b.0.hasCover { return a.0.hasCover }
            return a.0.addedAt > b.0.addedAt
        }
        return (Array(byDistance.prefix(limit).map(\.0.slug)), true)
    }

    private static func spread(_ list: [(Candidate, Int)], limit: Int) -> [String] {
        var byYear: [Int: [Candidate]] = [:]
        for (c, y) in list { byYear[y, default: []].append(c) }
        let years = byYear.keys.sorted(by: >)
        var queues = years.map { y in
            byYear[y]!.sorted { a, b in
                if a.hasCover != b.hasCover { return a.hasCover }
                return a.addedAt > b.addedAt
            }
        }
        var out: [String] = []
        var round = 0
        while out.count < limit {
            var took = false
            for i in queues.indices where round < queues[i].count {
                out.append(queues[i][round].slug)
                took = true
                if out.count == limit { break }
            }
            if !took { break }
            round += 1
        }
        queues.removeAll()
        return out
    }

    private static func isLeap(_ y: Int) -> Bool { (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
}
