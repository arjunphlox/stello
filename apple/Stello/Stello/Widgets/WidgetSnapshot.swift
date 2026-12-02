import Foundation

/// What the Home Screen and desktop widget shows, written by the app into the App Group
/// (`Widgets/widgets.json` + `Widgets/thumbs/*.jpg`) and read by the StelloWidgets
/// extension. It is a cache of what the app shows from your folders, never a source of
/// truth: delete it and the app writes it again. Plain JSON, so any script can read it.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    static let version = 2

    struct Picture: Codable, Equatable, Sendable {
        var slug: String
        var title: String
        /// File name in `thumbs/`.
        var thumb: String
        /// Width over height of the thumbnail.
        var aspect: Double
    }

    /// A view the widget can show: All, or one canvas (a saved view once the
    /// calendar and Constellation merge into one Canvas).
    struct View: Codable, Equatable, Sendable {
        var id: String
        var name: String
        /// Its saves that have a picture, in the order the widget steps through them.
        var pictures: [Picture]
        /// Saves in the view in all, pictures or not.
        var total: Int
    }

    var version: Int = Self.version
    var generatedAt: Date
    /// All first, then the open canvas, then the rest in the canvas menu's order.
    var views: [View]
}

/// Paths, keys and links shared by the app and the widget extension.
nonisolated enum WidgetCache {
    static let groupID = "group.com.arjunphlox.Stello"
    static let allViewID = "all"
    /// Pictures the widget steps through per view (All takes a fresh mix each day).
    static let picturesPerView = 40
    /// Long side of a thumbnail: sharp on a large Mac desktop widget, small on disk.
    static let thumbPixels = 640
    /// How long each picture shows by default (Edit widget offers others). Apple redraws
    /// widgets only at times the system picks, so this is a request, not a promise.
    static let pictureSeconds: TimeInterval = 60
    /// Pictures queued in one timeline (the widget asks for more when they run out).
    static let timelineLength = 60

    static let picturesKind = "StelloViewPictures"

    static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?
            .appending(path: "Widgets", directoryHint: .isDirectory)
    }
    static var snapshotURL: URL? { folder?.appending(path: "widgets.json") }
    static var thumbsFolder: URL? { folder?.appending(path: "thumbs", directoryHint: .isDirectory) }

    static func read() -> WidgetSnapshot? {
        guard let url = snapshotURL, let data = try? Data(contentsOf: url) else { return nil }
        guard let snap = try? decoder.decode(WidgetSnapshot.self, from: data), snap.version == WidgetSnapshot.version
        else { return nil }
        return snap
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

    // MARK: Links the widget opens

    static func itemLink(_ slug: String) -> URL {
        var c = URLComponents()
        c.scheme = "stello"; c.host = "item"; c.path = "/" + slug
        return c.url ?? URL(string: "stello://open")!
    }

    /// The Lock Screen widget's link: opens that view of the Canvas ("all" or a saved view).
    static func viewLink(_ id: String) -> URL {
        var c = URLComponents()
        c.scheme = "stello"; c.host = "view"; c.path = "/" + id
        return c.url ?? URL(string: "stello://open")!
    }

    enum Link: Equatable { case item(String), view(String) }

    static func parse(_ url: URL) -> Link? {
        guard url.scheme == "stello", url.host == "item" || url.host == "view" else { return nil }
        let rest = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !rest.isEmpty else { return nil }
        return url.host == "view" ? .view(rest) : .item(rest)
    }
}

/// Which pictures the widget steps through, and which one shows when. Pure, so tests pin it down.
nonisolated enum WidgetPictures {
    /// All: a mix of `limit` saves with pictures, the same all day and a new mix the
    /// next day, so the widget wanders the whole library rather than only the newest.
    static func dailyMix(_ slugs: [String], day: String, limit: Int = WidgetCache.picturesPerView) -> [String] {
        guard slugs.count > limit else { return shuffled(slugs, seed: day) }
        let ranked = slugs.map { ($0, fnv($0 + "|" + day)) }.sorted { $0.1 < $1.1 }
        return ranked.prefix(limit).map(\.0)
    }

    /// The same order every time for the same seed (no random state in the widget).
    static func shuffled(_ slugs: [String], seed: String) -> [String] {
        slugs.map { ($0, fnv($0 + "|" + seed)) }.sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// The picture showing at `date`: one step every `seconds`, plus the arrow's presses.
    static func index(at date: Date, count: Int, flips: Int, seconds: TimeInterval = WidgetCache.pictureSeconds) -> Int {
        guard count > 0 else { return 0 }
        let step = Int((date.timeIntervalSince1970 / seconds).rounded(.down))
        return ((step + flips) % count + count) % count
    }

    static func fnv(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
        // splitmix64 finish: a one-letter change (the next day) reshuffles everything.
        h ^= h >> 30; h = h &* 0xbf58476d1ce4e5b9
        h ^= h >> 27; h = h &* 0x94d049bb133111eb
        h ^= h >> 31
        return h
    }
}
