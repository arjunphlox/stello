import Foundation
import CoreGraphics

/// Whether the canvas's saves sit where you put them (`canvas`, the Free arrangement)
/// or are laid out by the app (`grid`: Time or Kind). Web `html.view-con`. An old saved
/// `split` opens Free.
enum CanvasViewMode: String, Sendable {
    case grid, split, canvas
}

/// How the one canvas lays out what it shows (Dec 1 2026, web `senapso.canvas.arrange`):
/// Time (the calendar, one row per year), Kind (a box per kind, newest first) or Free
/// (each save where you put it, positions kept per view; needs a saved view).
enum CanvasArrange: String, CaseIterable, Identifiable, Sendable {
    case time, kind, free
    var id: String { rawValue }
    var label: String {
        switch self {
        case .time: "Time"
        case .kind: "Kind"
        case .free: "Free"
        }
    }
}

/// A canvas doc, the same shape the web canvas and the folder files use
/// (`src/lib/projects.js`). World units match the web: a card is 274 wide, so a
/// card placed on the Mac sits in the same spot on the web, and back.
nonisolated struct CanvasDoc: Codable, Equatable, Sendable {
    /// 2 = starts empty, items only by drag-in (web `DOC_V`).
    static let version = 2

    struct Card: Codable, Equatable, Sendable {
        var slug: String
        var x: Double
        var y: Double
        var note: String?
        var state: String?
    }
    struct Link: Codable, Equatable, Sendable {
        var id: String
        var a: String
        var b: String
        var kind: String
        var label: String?
        var source: String?
    }
    struct Group: Codable, Equatable, Sendable {
        var id: String
        var name: String
        var slugs: [String]
        /// One or two lines on what ties the group together, written on request by the
        /// on-device model (Apple apps); kept in the canvas file.
        var summary: String?
    }
    struct Note: Codable, Equatable, Sendable {
        var id: String
        var kind: String
        var text: String
        var x: Double?
        var y: Double?
        var near: String?
        var slug: String?
        var rx: Double?
        var ry: Double?
        var slugs: [String]?
    }

    var v: Int? = CanvasDoc.version
    var name: String = "Library canvas"
    var groupBy: String? = "kind"
    var cards: [Card] = []
    var links: [Link] = []
    var groups: [Group] = []
    var notes: [Note] = []
    var dismissed: [String] = []
    /// The view's three-line sum-up (what it holds, its colours, the odd one out), written
    /// on request by the on-device model (Apple apps); kept in the view's file.
    var summary: String?

    init(name: String = "Library canvas") { self.name = name }

    // Lenient decode: the server drops unknown keys and may omit empty arrays.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        v = try c.decodeIfPresent(Int.self, forKey: .v)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Library canvas"
        groupBy = try c.decodeIfPresent(String.self, forKey: .groupBy)
        cards = try c.decodeIfPresent([Card].self, forKey: .cards) ?? []
        links = try c.decodeIfPresent([Link].self, forKey: .links) ?? []
        groups = try c.decodeIfPresent([Group].self, forKey: .groups) ?? []
        notes = try c.decodeIfPresent([Note].self, forKey: .notes) ?? []
        dismissed = try c.decodeIfPresent([String].self, forKey: .dismissed) ?? []
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
    }

    func card(_ slug: String) -> Card? { cards.first { $0.slug == slug } }
    func contains(_ slug: String) -> Bool { cards.contains { $0.slug == slug } }

    static func newID() -> String {
        String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(16))
    }
}

/// One saved canvas as `/api/projects` returns it (only the one-time move into the folder reads it).
nonisolated struct CanvasProject: Codable, Sendable {
    var id: String
    var name: String?
    var rev: Int
    var doc: CanvasDoc?
}

/// Web layout constants (canvas.js) so cards sit at the same world spots.
enum CanvasMetrics {
    /// Card width in world units (web `W`).
    static let cardWidth: CGFloat = 274
    /// The Senapso card at Constellation's centre: two card columns wide (web `SW`, `SH`).
    static let senapsoSize = CGSize(width: 2 * 274 + 16, height: 300)
    /// Gap between cards placed side by side or stacked (web `F_COL` / `F_ROW`).
    static let cardGap: CGFloat = 16
    /// A drop this close to a card snaps beside it (web `SNAP_GAP`).
    static let snapGap: CGFloat = 56

    /// Cover height for a card: the web's `coverRatio`, clamped 0.5…1.3.
    static func cardHeight(imageWidth: Int?, imageHeight: Int?, hasImage: Bool) -> CGFloat {
        if let w = imageWidth, let h = imageHeight, w > 0, h > 0 {
            return (cardWidth * min(1.3, max(0.5, CGFloat(h) / CGFloat(w)))).rounded()
        }
        return (cardWidth * (hasImage ? 0.6 : 0.62)).rounded()
    }
}
