import Foundation
import SwiftData

@Model
final class Item {
    /// Kept in delete history so folder writes can delete the item's file (`FolderWriteObserver`).
    @Attribute(.preserveValueOnDeletion) var id: UUID = UUID()
    var slug: String = ""
    var title: String = ""
    var sourceURL: String?
    var domain: String?
    var author: String?
    var summary: String?
    var bodyMarkdown: String?
    /// Readability-lite page text captured for AI enrichment + search — distinct from
    /// `bodyMarkdown`, which is user-authored content rendered as a "Notes" card.
    var extractedText: String?
    /// Words read from the item's cover by Vision (`ImageInsights`), for search. Written to
    /// the item's file as `image_text`.
    var imageText: String?
    /// The cover's main colours as JSON `["#rrggbb", …]`, biggest first, read from its
    /// pixels (`ImageInsights`). Written to the item's file as `palette`.
    var paletteJSON: String?
    /// `ImageInsights.version` once the background pass has read this item's cover
    /// (0 = not yet). Bumping the version re-reads every item.
    var imageInsightsVersion: Int = 0
    /// The cover's picture fingerprint for look-alikes and copies (`LookPrint`, Dec 6 2026):
    /// `v2:` + base64 of 768 signed bytes from Apple Vision. Written to the item's file as
    /// `look`, so the web compares the same fingerprints.
    var lookPrint: String?
    /// `LookPrint.version` once the look-alike pass has read this item's cover (0 = not yet).
    var lookVersion: Int = 0
    /// `active`, or `gone` when the source page answered 404/410 (item + saved image kept).
    var status: String = "active"
    var needsReview: Bool = true
    var addedAt: Date = Date.now
    var analyzedAt: Date?
    var updatedAt: Date = Date.now
    var lastOpenedAt: Date?
    var openCount: Int = 0
    var enrichmentStatus: String = "pending"
    var enrichmentError: String?
    /// Card type: `typeface`, `website`, `individual`, `studio`, `foundry`, `place`, `music`,
    /// `product`, `post`, `tool`, `resource`, `book`, `course`, `article`, or `link` (default).
    var kind: String = "link"
    /// Codable per-kind metadata (`TypefaceMeta`, `WebsiteMeta`, …) encoded as JSON.
    var metadataJSON: String?
  /// JSON-encoded `[String]` of suggested why-saved reasons from AI enrichment.
    var whySavedSuggestionsJSON: String?

    /// JSON-encoded `[ItemTag]`, nil when the item has none. Read and write through `tags`.
    var tagsJSON: String?
    /// Width over height of the cover the card shows, or 0 for no cover. Kept here so the
    /// grid can place every card without reading image rows or bytes.
    var coverAspect: Double = 0
    /// Bumped on save when any of the item's images or snippets change, so SwiftData's
    /// change history names the item and the web sync bridge sends the new list.
    /// Set by `SyncChildTracking`; never set it by hand.
    var imagesChangedAt: Date?
    var snippetsChangedAt: Date?

    @Transient var tagCache = ItemTagCache()

    @Relationship(deleteRule: .cascade, inverse: \ItemImage.item)
    var images: [ItemImage]?

    @Relationship(deleteRule: .cascade, inverse: \Snippet.item)
    var snippets: [Snippet]?

    @Relationship(deleteRule: .cascade, inverse: \LocalAttachment.item)
    var attachments: [LocalAttachment]?

    init(
        id: UUID = UUID(),
        slug: String = "",
        title: String = "",
        sourceURL: String? = nil,
        domain: String? = nil,
        author: String? = nil,
        summary: String? = nil,
        bodyMarkdown: String? = nil,
        extractedText: String? = nil,
        status: String = "active",
        needsReview: Bool = true,
        addedAt: Date = .now,
        analyzedAt: Date? = nil,
        updatedAt: Date = .now,
        enrichmentStatus: String = "pending",
        enrichmentError: String? = nil,
        kind: String = "link",
        metadataJSON: String? = nil,
        whySavedSuggestionsJSON: String? = nil
    ) {
        self.id = id
        self.slug = slug
        self.title = title
        self.sourceURL = sourceURL
        self.domain = domain
        self.author = author
        self.summary = summary
        self.bodyMarkdown = bodyMarkdown
        self.extractedText = extractedText
        self.status = status
        self.needsReview = needsReview
        self.addedAt = addedAt
        self.analyzedAt = analyzedAt
        self.updatedAt = updatedAt
        self.enrichmentStatus = enrichmentStatus
        self.enrichmentError = enrichmentError
        self.kind = kind
        self.metadataJSON = metadataJSON
        self.whySavedSuggestionsJSON = whySavedSuggestionsJSON
    }
}

// Hashable conformance required for NavigationLink(value:).
extension Item: Hashable {
    /// Same object first: a context hands out one object per row, so comparing a list of
    /// cards with itself never reads `id` from the store (Dec 11 2026 launch profile on
    /// the Mac: 88 ms of the first 2.5 s went to these reads).
    static func == (lhs: Item, rhs: Item) -> Bool { lhs === rhs || lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// MARK: - Read from the cover (ImageInsights)

extension Item {
    /// Bump to re-read every item's cover (`imageInsightsVersion`).
    nonisolated static let currentImageInsightsVersion = 1

    /// The cover's main colours, `#rrggbb`, biggest first (`paletteJSON`).
    var palette: [String] {
        guard let json = paletteJSON, let list = try? JSONDecoder().decode([String].self, from: Data(json.utf8)) else { return [] }
        return list
    }

    /// Bump to make every cover's fingerprint again (`lookVersion`, `LookPrint`).
    nonisolated static let currentLookVersion = 1
    /// The fingerprint's prefix: Vision's feature-print revision. Others can't be compared.
    nonisolated static let lookPrefix = "v2:"

    /// `paletteJSON` for a list of colours; nil when there are none.
    nonisolated static func encodePalette(_ hexes: [String]) -> String? {
        guard !hexes.isEmpty, let data = try? JSONEncoder().encode(hexes) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
