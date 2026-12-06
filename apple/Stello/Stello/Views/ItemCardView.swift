import SwiftUI
import SwiftData
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Reports the domain pill's rendered height so the review badge circle can match it exactly.
private struct DomainPillHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// Image-forward masonry card mirroring the Stello web app: OG images with title/domain
/// overlays; text cards use a tinted block with the same overlay treatment.
struct ItemCardView: View {
    let item: Item
    var isSelected: Bool = false
    /// Concrete grid column count (auto or forced) — drives title scaling and overlay visibility.
    var resolvedColumns: Int = 2
    /// Width of the card on screen, in points. Covers are decoded at this size, not the
    /// stored size; 0 means unknown (falls back to 1200 px on the long side).
    var columnWidth: CGFloat = 0
    /// Width in points the cover is really drawn at, when the card is scaled after
    /// layout (the calendar). nil = `columnWidth`, decoded in 200 px steps.
    var coverDrawWidth: CGFloat? = nil
    /// The calendar's full view: the card fills the frame, so no hover title or dimming,
    /// and the cover decodes sharp at its full size.
    var fullView: Bool = false
    /// The full view's strip can show another of the save's pictures in place of the cover.
    var shownImage: ItemImage? = nil
    /// The calendar's cards: the cover comes from `TimeGridCovers` (made off the main
    /// thread, kept on disk). The card never reads or decodes it, so it can be placed at
    /// once: its colour shows, with the pill and badges, until the picture lands.
    var grid: GridCover? = nil
    /// The full view: the calendar's bitmap, shown while the full-size one decodes.
    var gridFallback: CGImage? = nil
    var onOpen: (() -> Void)? = nil

    struct GridCover {
        let slot: TimeGridCoverSlot
        let color: Color
    }

    @Environment(\.appTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.displayScale) private var displayScale
    @Environment(\.enrichmentCoordinator) private var enrichmentCoordinator

    #if os(macOS)
    @State private var isHovered = false
    #endif
    @State private var isDropTargeted = false
    /// Cross-platform: `.onHover` only fires from a pointer (macOS/iPadOS trackpad),
    /// never from a touch, so this doubles as the pointer-vs-touch signal for the badge.
    @State private var isReviewBadgeHovered = false
    /// Measured from the domain pill via `DomainPillHeightKey` so the review badge's
    /// circle diameter matches it exactly instead of a hardcoded constant.
    @State private var domainPillHeight: CGFloat = 0
    /// The key whose bitmap has arrived, which redraws the card from the cache.
    @State private var decodedCoverKey: String?
    @State private var undecodableCoverKey: String?
    @State private var armed = false

    @State private var showMarkdownExporter = false
    @State private var showImageExporter = false
    @State private var showBundleExporter = false
    @State private var exportMarkdownText = ""
    @State private var exportImageData = Data()
    @State private var exportBundleData = Data()

    private static let visualCornerRadius: CGFloat = 4
    private static let selectionOutlineOffset: CGFloat = 4
    private var primaryImage: ItemImage? { shownImage ?? item.coverImage }

    // Byte count is remembered per image (ItemImage.renderableByteCount), so these
    // don't read the cover file from disk on every render.
    private var hasImage: Bool { (primaryImage?.renderableByteCount ?? 0) > 0 || folderCover != nil }

    /// For the menus, which are built with every card on screen: a calendar card asks
    /// `TimeGridCovers` instead of loading the cover's bytes to find out.
    private var menuHasImage: Bool { grid.map { !$0.slot.none } ?? hasImage }

    /// No cover bytes in the library: the cover file in the folder, drawn straight from
    /// there (`FolderCovers`, Dec 6 2026).
    private var folderCover: URL? {
        guard shownImage == nil, let url = FolderCovers.shared.url(for: item.id),
              (primaryImage?.renderableByteCount ?? 0) == 0 else { return nil }
        return url
    }

    /// The cover, whatever size it's drawn at.
    private var coverBaseKey: String {
        if folderCover != nil { return FolderCovers.key(item.id) }
        return "\(item.id.uuidString)-\(primaryImage?.renderableByteCount ?? 0)" + (shownImage != nil ? "-\(shownImage!.persistentModelID.hashValue)" : "")
    }

    private var coverCacheKey: String { "\(coverBaseKey)-\(coverDecodePixels)" }

    /// Long side, in pixels, that fills the card at this screen's scale. Rounded up to
    /// steps of 200 so a small window resize reuses the bitmap already decoded.
    static let fullViewPixels = 4096

    private var coverDecodePixels: Int {
        // The detail and full views decode the picture once, at its largest (4096), so a
        // zoom doesn't decode it again every 20 px and stutter (Dec 3 2026).
        if fullView { return Self.fullViewPixels }
        if let coverDrawWidth {
            return CoverImageCache.exactPixels(width: coverDrawWidth, scale: displayScale, aspect: aspect)
        }
        return CoverImageCache.decodePixels(columnWidth: columnWidth, scale: displayScale, aspect: aspect)
    }

    private func decodeCover() async {
        guard hasImage else { return }
        let key = coverCacheKey
        // Reuse a bitmap already in memory before loading the cover file (a narrower
        // card after the panel opens needs no new decode).
        if CoverImageCache.reusable(key: key, maxPixels: coverDecodePixels, cover: coverBaseKey) != nil {
            decodedCoverKey = key
            return
        }
        if let url = folderCover {
            // Not marked undecodable when nothing comes: iCloud may still be bringing it.
            if await CoverImageCache.decodeFile(url, key: key, maxPixels: coverDecodePixels, cover: coverBaseKey) != nil {
                decodedCoverKey = key
            }
            return
        }
        guard let data = primaryImage?.data else { return }
        if await CoverImageCache.decode(data, key: key, maxPixels: coverDecodePixels, cover: coverBaseKey) != nil {
            await recordCoverSizeIfMissing(data)
            decodedCoverKey = key
        } else {
            undecodableCoverKey = key
        }
    }

    /// A cover saved without its size got the 1200×630 default box, so a portrait book
    /// cover sat letterboxed in a short card. Read the real size from the image header
    /// once and store it, as the web does with /api/item-dims (parity pass, Nov 22 2026).
    private func recordCoverSizeIfMissing(_ data: Data) async {
        guard let cover = primaryImage, cover.width == nil || cover.height == nil else { return }
        let size = await Task.detached(priority: .utility) { CoverImageCache.pixelSize(of: data) }.value
        guard let size, cover.width == nil || cover.height == nil else { return }
        cover.width = size.width
        cover.height = size.height
        item.refreshCoverAspect()
    }

    /// The cover's own aspect ratio (a portrait book cover stays portrait); the OG default
    /// only when the image carries no size.
    private var aspect: CGFloat {
        if let img = primaryImage, let w = img.width, let h = img.height, w > 0, h > 0 {
            return CGFloat(w) / CGFloat(h)
        }
        if folderCover != nil, item.coverAspect > 0 { return CGFloat(item.coverAspect) }   // a folder cover's shape
        return 1200.0 / 630.0
    }

    private var isVideoCard: Bool {
        item.hasVideoAttachment || item.coverImage?.label == "video"
    }

    /// SwiftUI observes `@Model` properties read during body evaluation, so this reads
    /// `item.needsReview` fresh on every render — no cache/invalidation plumbing needed.
    private var isAwaitingReview: Bool {
        AwaitingReviewFilter.isEligible(item)
    }

    private var showCardOverlays: Bool { resolvedColumns <= 9 && lite & 8 == 0 }

    private var scaledTitleSize: CGFloat {
        resolvedColumns <= 5 ? 16 : max(12, 16 - CGFloat(resolvedColumns - 5))
    }

    private var scaledPillSize: CGFloat {
        resolvedColumns <= 5 ? 11 : max(9, 11 - 0.5 * CGFloat(resolvedColumns - 5))
    }

    private var coverImageData: Data? { item.coverImage?.data }
    /// For a menu action only: the library's bytes, else the folder's cover file.
    private var coverBytesOnDemand: Data? { coverImageData ?? folderCover.flatMap { try? Data(contentsOf: $0) } }

    private var sourceURL: URL? {
        guard let urlString = item.sourceURL, !urlString.isEmpty else { return nil }
        return URL(string: urlString)
    }

    private var exportBaseName: String {
        let base = item.slug.isEmpty ? item.title : item.slug
        let sanitized = base
            .replacingOccurrences(of: "/", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return sanitized.isEmpty ? "item" : sanitized
    }

    private var dominantColor: Color? {
        let colorTags = item.tags
            .filter { $0.category == "color" }
            .sorted { $0.weight > $1.weight }
        for t in colorTags { if let c = Self.namedColor(t.name) { return c } }
        return nil
    }

    var body: some View {
        // A plain card (the one rule, `FolderShow`): a folder file Stello can't read yet.
        if let plain = FolderSources.shared.plain(for: item.id) {
            plainCard(plain)
        } else {
            itemCard
        }
    }

    /// The file icon, the file name and why it's plain. No menu, no drops: it isn't an item.
    private func plainCard(_ plain: FolderSources.PlainFile) -> some View {
        ZStack {
            (theme.mode == .light ? theme.borderSubtle : theme.surfaceRaised)
            VStack(spacing: 6) {
                Image(systemName: "doc.text")
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(theme.textDim)
                Text(plain.title)
                    .font(.karst(.caption))
                    .foregroundStyle(theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                Text(plain.note)
                    .font(.karst(.caption2))
                    .foregroundStyle(theme.textDim)
                    .multilineTextAlignment(.center)
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, minHeight: 140)
        .clipShape(RoundedRectangle(cornerRadius: Self.visualCornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var itemCard: some View {
        cardContent
            .onAppear {
                WebLibraryImporter.prioritize(item)
                // The calendar's cards never touch the cover's bytes on the main thread.
                if grid == nil { item.refreshCoverAspect() }
                #if os(macOS) && DEBUG
                // Screenshot runs: `-screenshotHoverSlug <slug>` shows that card hovered.
                if let s = UserDefaults.standard.string(forKey: "screenshotHoverSlug"), s == item.slug { isHovered = true }
                #endif
            }
            .task(id: grid == nil ? coverCacheKey : "") {
                if grid == nil { await decodeCover() } else if Self.liteMask & 16 != 0 {
                    try? await Task.sleep(for: .milliseconds(400))
                    armed = true
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Self.visualCornerRadius, style: .continuous))
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: Self.visualCornerRadius, style: .continuous)
                        .stroke(theme.accentColor, lineWidth: 1)
                        .padding(-Self.selectionOutlineOffset)
                } else if isDropTargeted {
                    RoundedRectangle(cornerRadius: Self.visualCornerRadius, style: .continuous)
                        .stroke(theme.accentColor.opacity(0.85), lineWidth: 2)
                        .padding(-2)
                }
            }
            .when(lite & 4 == 0) {
                $0.onDrop(of: DropImportService.attachDropTypes, isTargeted: $isDropTargeted) { providers in
                    DropImportService.attachToItem(item, from: providers, context: context)
                }
            }
            .onPreferenceChange(DomainPillHeightKey.self) { domainPillHeight = $0 }
            #if os(macOS)
            .onHover { isHovered = fullView ? false : $0 }
            #endif
            #if os(iOS)
            .when(lite & 1 == 0) { $0.contextMenu(menuItems: { cardContextMenu }, preview: { cardPreview }) }
            // hold, then move: the picture file comes along (Photos' way; Mac: CanvasDragOutMonitor)
            .when(lite & 4 == 0) { $0.modifier(DragOutModifier(item: item)) }
            #else
            .contextMenu { cardContextMenu }
            #endif
            .when(lite & 2 == 0) { $0
            .fileExporter(
                isPresented: $showMarkdownExporter,
                document: MarkdownExportDocument(text: exportMarkdownText),
                contentType: .plainText,
                defaultFilename: "\(exportBaseName).md"
            ) { _ in }
            .fileExporter(
                isPresented: $showImageExporter,
                document: ImageExportDocument(data: exportImageData),
                contentType: Self.imageExportType(for: exportImageData),
                defaultFilename: "\(exportBaseName).\(Self.imageExportExtension(for: exportImageData))"
            ) { _ in }
            .fileExporter(
                isPresented: $showBundleExporter,
                document: ZipExportDocument(data: exportBundleData),
                contentType: .zip,
                defaultFilename: "\(exportBaseName).zip"
            ) { _ in }
            }
    }

    /// Test switch (`-gridLite <bits>`, calendar cards only): 1 no menu, 2 no export
    /// sheets, 4 no drop or drag, 8 no pill or badges. Times what each costs a zoom.
    static let liteMask = UserDefaults.standard.integer(forKey: "gridLite")
    private var lite: Int {
        guard grid != nil else { return 0 }
        // 16: the menu, export sheets, drop and drag join a card once it has been in view 0.4 s.
        if Self.liteMask & 16 != 0 { return armed ? 0 : 7 }
        return Self.liteMask
    }

    @ViewBuilder private var cardContent: some View {
        // Reading this makes the card redraw when its bitmap lands in the cache.
        let _ = decodedCoverKey
        // A width change keeps the last bitmap on screen while the new size decodes.
        if let grid {
            gridContent(grid)
        } else if hasImage, let cover = CoverImageCache.decodedImage(forKey: coverCacheKey)
            ?? CoverImageCache.anyDecodedImage(forCover: coverBaseKey)
            ?? (shownImage == nil ? gridFallback : nil) {
            imageCard(Image(decorative: cover, scale: 1), cover: cover)
        } else if hasImage, undecodableCoverKey != coverCacheKey {
            // Same size as the cover, so nothing shifts when the bitmap arrives.
            placeholderGradient
                .aspectRatio(aspect, contentMode: .fit)
                .frame(maxWidth: .infinity)
        } else if isVideoCard {
            videoCard
        } else {
            glyphTile(glyph: fallbackGlyph)
        }
    }

    /// A calendar card: its picture, or its colour while the picture is on its way
    /// (never a stretched small one), or the imageless tile.
    @ViewBuilder private func gridContent(_ g: GridCover) -> some View {
        if let img = g.slot.image {
            imageCard(Image(decorative: img, scale: 1), cover: img,
                      aspect: CGFloat(img.width) / CGFloat(max(1, img.height)))
        } else if g.slot.none {
            if isVideoCard { videoCard } else { glyphTile(glyph: fallbackGlyph) }
        } else {
            cardOverlays(hoverDim(g.color.frame(maxWidth: .infinity, maxHeight: .infinity)))
        }
    }

    private func imageCard(_ img: Image, cover: CGImage, aspect fixed: CGFloat? = nil) -> some View {
        cardOverlays(hoverDim(
            img
                .resizable()
                .aspectRatio(fixed ?? aspect, contentMode: .fit)
                .overlay {
                    // Detail view only: Live Text and subject lift-out on the picture.
                    if fullView { LiveTextOverlay(image: cover, key: coverBaseKey) }
                }
                .frame(maxWidth: .infinity)
        ))
    }

    /// The domain pill, review badge and post badges over a card's picture.
    private func cardOverlays<V: View>(_ v: V) -> some View {
        v
        .overlay(alignment: .bottomTrailing) {
            if showCardOverlays {
                domainPill.padding(10).padding(.leading, isAwaitingReview ? 24 : 0)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if showCardOverlays {
                reviewBadge.padding(10)
            }
        }
        .overlay(alignment: .topTrailing) {
            if showCardOverlays {
                postBadges.padding(10)
            }
        }
    }

    private var videoCard: some View {
        hoverDim(
            ZStack {
                placeholderGradient
                VStack(spacing: 6) {
                    Image(systemName: "film")
                        .font(.system(size: 28, weight: .light))
                    Text("Video")
                        .font(.karst(.subheadline, weight: .medium))
                }
                .foregroundStyle(theme.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 140)
        )
        .overlay(alignment: .bottomTrailing) {
            if showCardOverlays {
                domainPill.padding(10).padding(.leading, isAwaitingReview ? 24 : 0)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if showCardOverlays {
                reviewBadge.padding(10)
            }
        }
    }

    /// Imageless card: the neutral card surface with one type glyph centred in a 32pt
    /// square (Arjun, 11 Nov 2026: the accent tile was too loud). Tools and resources use
    /// their subtype glyph; everything else its kind's glyph. The title shows on hover.
    private func glyphTile(glyph: String) -> some View {
        hoverDim(glyphSurface(glyph: glyph))
        .overlay(alignment: .bottomTrailing) {
            if showCardOverlays {
                domainPill.padding(10).padding(.leading, isAwaitingReview ? 24 : 0)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if showCardOverlays {
                reviewBadge.padding(10)
            }
        }
    }

    private func glyphSurface(glyph: String) -> some View {
        ZStack {
            // Sand 3 in dark; sand 4 in light, where sand 3 is nearly the page tone.
            (theme.mode == .light ? theme.borderSubtle : theme.surfaceRaised)
            Image(systemName: glyph)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 32, height: 32)
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(theme.textDim)
        }
        .frame(maxWidth: .infinity, minHeight: 140)
    }

    /// The one glyph an imageless card shows, text-only cards included (Arjun, 11 Nov
    /// 2026): Tool/Resource subtype, else the kind, else a note glyph for link-less notes.
    private var fallbackGlyph: String {
        if let toolMeta = item.toolMeta() { return Self.toolGlyph(toolMeta.subtype) }
        if let resourceMeta = item.resourceMeta() { return Self.resourceGlyph(resourceMeta.subtype) }
        if item.kind.isEmpty || item.kind == "link", (item.sourceURL ?? "").isEmpty { return "doc.text" }
        return Self.kindGlyph(item.kind)
    }

    private static func toolGlyph(_ subtype: String?) -> String {
        switch subtype {
        case "library": return "chevron.left.forwardslash.chevron.right"
        case "extension": return "puzzlepiece.extension"
        case "AI model": return "cpu"
        case "app": return "app"
        default: return "globe"
        }
    }

    /// Kind glyph for an imageless card with no text (web app: same set, Phosphor icons).
    static func kindGlyph(_ kind: String) -> String {
        switch kind {
        case "typeface": return "textformat"
        case "website": return "globe"
        case "individual": return "person"
        case "studio": return "person.3"
        case "foundry": return "character.textbox"
        case "place": return "mappin.and.ellipse"
        case "music": return "music.note"
        case "product": return "bag"
        case "post": return "text.bubble"
        case "book": return "book"
        case "course": return "graduationcap"
        case "article": return "doc.richtext"
        case "tool": return "globe"
        case "resource": return "square.stack.3d.up"
        default: return "link"
        }
    }

    private static func resourceGlyph(_ subtype: String?) -> String {
        switch subtype {
        case "plugin": return "puzzlepiece.extension"
        case "widget": return "square.grid.2x2"
        case "file": return "doc"
        case "template": return "rectangle.3.group"
        case "component": return "square.on.square"
        case "pen": return "chevron.left.forwardslash.chevron.right"
        case "mockup": return "photo"
        case "icon set": return "star.square.on.square"
        case "reading list": return "books.vertical"
        case "library": return "shippingbox"
        default: return "square.stack.3d.up"
        }
    }

    /// Loading and video tiles: the neutral card surface the icon tiles use, never a
    /// colour (Arjun, 11 Nov 2026: no accent or tinted tiles on imageless cards).
    private var placeholderGradient: some View {
        theme.mode == .light ? theme.borderSubtle : theme.surfaceRaised
    }

    #if os(iOS)
    private var previewWidth: CGFloat {
        let screenWidth = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.screen.bounds.width }
            .first ?? 390
        return min(screenWidth - 32, 380)
    }

    @ViewBuilder private var cardPreview: some View {
        cardPreviewBody
            .frame(width: previewWidth)
            .clipShape(RoundedRectangle(cornerRadius: Self.visualCornerRadius, style: .continuous))
    }

    @ViewBuilder private var cardPreviewBody: some View {
        if let g = grid, let cg = g.slot.image {
            // The calendar's own bitmap: no cover bytes read on the main thread.
            Image(decorative: cg, scale: 1)
                .resizable()
                .aspectRatio(CGFloat(cg.width) / CGFloat(max(1, cg.height)), contentMode: .fit)
                .overlay(alignment: .top) { previewTitleOverlay }
                .overlay(alignment: .bottomTrailing) { domainPill.padding(10) }
        } else if grid == nil, hasImage, let data = primaryImage?.data, let img = Self.platformImage(data, cacheKey: coverCacheKey) {
            img
                .resizable()
                .aspectRatio(aspect, contentMode: .fit)
                .overlay(alignment: .top) { previewTitleOverlay }
                .overlay(alignment: .bottomTrailing) { domainPill.padding(10) }
        } else {
            glyphSurface(glyph: fallbackGlyph)
                .overlay(alignment: .top) { previewTitleOverlay }
                .overlay(alignment: .bottomTrailing) { domainPill.padding(10) }
        }
    }

    @ViewBuilder private var previewTitleOverlay: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [.black.opacity(0.82), .black.opacity(0.45), .black.opacity(0)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 96)
            .frame(maxWidth: .infinity, alignment: .top)
            .allowsHitTesting(false)

            if !item.title.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.karst(.title3, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(3)
                    if let kindLine = item.cardKindLine {
                        Text(kindLine)
                            .font(.karst(.footnote, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                    }
                }
                .shadow(color: .black.opacity(0.4), radius: 2)
                .padding(10)
            }
        }
    }
    #endif

    #if os(macOS)
    @ViewBuilder private var macTitleBadge: some View {
        if !item.title.isEmpty {
            // Web `.card-title-badge`: top 12, sides 12, bottom 40, overflow hidden, so the
            // title only uses the space above the pill row. Lines that don't fit are
            // dropped; on a card too short for one line the title doesn't show at all,
            // and never sits behind the domain pill.
            GeometryReader { geo in
                let room = geo.size.height - 52
                let line = scaledTitleSize * 1.3
                // Too small for a readable title (narrow, or under two lines of room): only the
                // URL pill shows, never a title cut off mid-word (Arjun, Nov 30).
                if room >= line * 2, geo.size.width >= 140 {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.karst(size: scaledTitleSize, weight: .medium))
                            // light on the darkened cover in both themes (prototype `.ot` #eeeeec)
                            .foregroundStyle(Color(white: 0.93))
                            .lineLimit(max(1, min(4, Int(room / line))))
                        // Per-kind one-liner (product: "₹2,699 · Stuffcool" / "via @handle";
                        // book: "Thomas H. Cormen +3 · 2009"; course: "Maven · Cohort"; article:
                        // "simonwillison.net · 6 min").
                        if let kindLine = item.cardKindLine, room >= line * 2 {
                            Text(kindLine)
                                .font(.karst(size: scaledPillSize + 1, weight: .medium))
                                .foregroundStyle(Color(white: 0.93).opacity(0.65))
                                .lineLimit(1)
                        }
                    }
                    .frame(width: max(0, geo.size.width - 24), height: room, alignment: .topLeading)
                    .clipped()
                    .offset(x: 12, y: 12)
                }
            }
            .opacity(isHovered ? 1 : 0)
            .offset(y: isHovered ? 0 : -4)
            .animation(.easeOut(duration: 0.18), value: isHovered)
            .allowsHitTesting(false)
        }
    }
    #endif

    @ViewBuilder private var domainPill: some View {
        let label = item.displayLink
        if !label.isEmpty {
            let tint = dominantColor ?? .white
            Text(label)
                .font(.karst(size: scaledPillSize, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(tint.opacity(0.22))
                // Web `backdrop-filter: blur(6px)`: the image's own text blurs behind the
                // label instead of reading through it.
                .background { Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark) }
                .foregroundStyle(.white)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.5))
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(key: DomainPillHeightKey.self, value: geo.size.height)
                    }
                }
                // Fades out (no layout jump) while the review badge is expanded, so the
                // two bottom-corner overlays never fight for attention at once.
                .opacity(isReviewBadgeHovered ? 0 : 1)
                .scaleEffect(isReviewBadgeHovered ? 0.92 : 1)
                .animation(.smooth(duration: 0.22), value: isReviewBadgeHovered)
        }
    }

    /// Post marks (top-right of an image card): play for a video, "GIF", a count for a
    /// carousel (mediaCount > 1), and a small "AI" for AI art. The image is the headline —
    /// these stay small and fade out under the macOS hover title.
    @ViewBuilder private var postBadges: some View {
        if let meta = item.postMeta() {
            let count = meta.mediaCount ?? 0
            let isVideo = meta.mediaType == "video"
            let isGIF = meta.mediaType == "gif"
            if isVideo || isGIF || count > 1 || meta.isAIArt {
                HStack(spacing: 4) {
                    if isVideo {
                        cardBadge { Image(systemName: "play.fill") }
                            .accessibilityLabel("Video")
                    }
                    if isGIF {
                        cardBadge { Text("GIF") }
                    }
                    if count > 1 {
                        cardBadge {
                            HStack(spacing: 2) {
                                Image(systemName: "square.on.square")
                                Text("\(count)")
                            }
                        }
                        .accessibilityLabel("\(count) media")
                    }
                    if meta.isAIArt {
                        cardBadge { Text("AI") }
                            .accessibilityLabel("AI art")
                    }
                }
                #if os(macOS)
                .opacity(isHovered ? 0 : 1)
                .animation(.easeOut(duration: 0.18), value: isHovered)
                #endif
                .allowsHitTesting(false)
            }
        }
    }

    private func cardBadge<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        label()
            .font(.karst(size: scaledPillSize, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.45))
            .foregroundStyle(.white)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.5))
    }

    /// Bottom-left counterpart to `domainPill`: a static outlined circle for items awaiting
    /// review (`eye.fill`); on pointer platforms it expands into a capsule revealing a
    /// "Review" label on hover. Tapping/clicking routes through the same `onOpen` callback
    /// the context menu's "Open" action uses — no parallel navigation path.
    @ViewBuilder private var reviewBadge: some View {
        if isAwaitingReview {
            // Matches the domain pill's own height so the two bottom-corner badges align;
            // falls back to the pill's own font+padding formula before the first layout pass.
            let diameter = domainPillHeight > 0 ? domainPillHeight : scaledPillSize + 6
            let tint = dominantColor ?? .white

            Button {
                onOpen?()
            } label: {
                HStack(spacing: isReviewBadgeHovered ? 4 : 0) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: scaledPillSize, weight: .medium))
                    if isReviewBadgeHovered {
                        Text("Review")
                            .font(.karst(size: scaledPillSize, weight: .medium))
                            .lineLimit(1)
                            .fixedSize()
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, isReviewBadgeHovered ? 10 : 0)
                .frame(width: isReviewBadgeHovered ? nil : diameter, height: diameter)
                .foregroundStyle(.white)
                .background(tint.opacity(0.22))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .contentShape(Capsule())
            .onHover { isReviewBadgeHovered = $0 }
            .animation(.smooth(duration: 0.22), value: isReviewBadgeHovered)
            .accessibilityLabel("Awaiting review")
            .help("Awaiting review")
        }
    }

    @ViewBuilder
    private func hoverDim<Content: View>(_ content: Content) -> some View {
        #if os(macOS)
        // The hover title sits under the domain pill and review badge (web z-order:
        // title 2, pill 3), so the pill never has text drawn over it.
        content
            .colorMultiply(isHovered ? Color(white: 0.175) : .white)
            .animation(.easeOut(duration: 0.18), value: isHovered)
            .overlay(alignment: .topLeading) {
                if showCardOverlays { macTitleBadge }
            }
        #else
        content
        #endif
    }

    // MARK: - Context menu

    /// A selected card's menu acts on the whole grid selection (`GridSelection`).
    @ViewBuilder private var cardContextMenu: some View {
        if onOpen != nil, GridSelection.shared.contains(item) {
            BulkMenuItems(selection: GridSelection.shared)
        } else {
            singleItemMenu
        }
    }

    @ViewBuilder private var singleItemMenu: some View {
        if let onOpen {
            Button(action: onOpen) {
                Label("Open", systemImage: "arrow.up.right")
            }
            Button {
                withAnimation(.smooth(duration: 0.2)) { GridSelection.shared.toggle(item) }
            } label: {
                Label("Select", systemImage: "checkmark.circle")
            }
        }

        if fullView, hasImage {
            Button { saveCutout() } label: {
                Label("Save Cutout", systemImage: "person.crop.rectangle.badge.plus")
            }
        }

        // Web #97: every platform can send a card to the canvas from its menu.
        if CanvasStore.shared.doc.contains(item.slug) {
            Button {
                CanvasStore.shared.showOnCanvas(item.slug)
            } label: {
                Label("Show on Canvas", systemImage: "point.3.connected.trianglepath.dotted")
            }
        } else {
            Button {
                let img = item.coverImage
                CanvasStore.shared.addFromMenu(item.slug, height: CanvasMetrics.cardHeight(
                    imageWidth: img?.width, imageHeight: img?.height,
                    hasImage: !(img?.data?.isEmpty ?? true)))
            } label: {
                Label("Add to Canvas", systemImage: "plus.rectangle.on.rectangle")
            }
        }

        Button {
            enrichmentCoordinator.scheduleEnrichment(for: item, context: context, force: true)
        } label: {
            Label("Enrich", systemImage: "sparkles")
        }

        if let url = sourceURL {
            ShareLink(item: url) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            Button {
                copyText(url.absoluteString)
            } label: {
                Label("Copy Link", systemImage: "link")
            }
        }

        Menu {
            Button {
                copyText(item.title)
            } label: {
                Label("Copy Title", systemImage: "textformat")
            }
            Button {
                copyText(markdownExport())
            } label: {
                Label("Copy Details (Markdown)", systemImage: "doc.text")
            }
            // `hasImage` uses the remembered byte count: building the menu must not load
            // the cover file (the menu is built with the card, for every card on screen).
            if menuHasImage {
                Button {
                    if let data = coverBytesOnDemand { copyImage(data) }
                } label: {
                    Label("Copy Image", systemImage: "photo")
                }
            }
        } label: {
            Label("Copy", systemImage: "doc.on.doc")
        }

        Menu {
            Button {
                exportMarkdownText = markdownExport()
                showMarkdownExporter = true
            } label: {
                Label("Download Markdown", systemImage: "doc.text")
            }
            if menuHasImage {
                Button {
                    guard let data = coverBytesOnDemand else { return }
                    exportImageData = data
                    showImageExporter = true
                } label: {
                    Label("Download Image", systemImage: "photo")
                }
            }
            Button {
                beginFullItemExport()
            } label: {
                Label("Download Full Item", systemImage: "shippingbox")
            }
        } label: {
            Label("Download", systemImage: "arrow.down.circle")
        }

        Divider()

        Button(role: .destructive, action: deleteItem) {
            Label("Delete", systemImage: "trash")
        }
    }

    private func deleteItem() {
        context.delete(item)
        try? context.save()
    }

    private func beginFullItemExport() {
        do {
            exportBundleData = try ItemBundleExporter.createBundleZip(
                exportName: exportBaseName,
                markdown: markdownExport(),
                images: item.images ?? [],
                snippets: item.snippets ?? [],
                videoAttachments: item.attachments ?? []
            )
            showBundleExporter = true
        } catch {
            // Bundle assembly failed — skip presenting an empty exporter.
        }
    }

    private func markdownExport() -> String { Self.markdown(for: item) }

    /// Title, summary, URL / domain / saved / tags, notes (also the grid selection's Copy Details).
    static func markdown(for item: Item) -> String {
        var lines: [String] = []

        if !item.title.isEmpty {
            lines.append("# \(item.title)")
            lines.append("")
        }

        if let summary = item.summary, !summary.isEmpty {
            lines.append(summary)
            lines.append("")
        }

        var metadata: [String] = []
        if let url = item.sourceURL, !url.isEmpty {
            metadata.append("- **URL:** \(url)")
        }
        if let domain = item.domain, !domain.isEmpty {
            metadata.append("- **Domain:** \(domain)")
        }
        metadata.append("- **Saved:** \(Self.exportDateFormatter.string(from: item.addedAt))")

        let tagNames = item.tags
            .map(\.name)
            .filter { !$0.isEmpty }
        if !tagNames.isEmpty {
            metadata.append("- **Tags:** \(tagNames.joined(separator: ", "))")
        }

        if !metadata.isEmpty {
            lines.append(contentsOf: metadata)
            lines.append("")
        }

        let snippets = (item.snippets ?? []).filter { !$0.text.isEmpty }
        if !snippets.isEmpty {
            lines.append("## Notes")
            lines.append("")
            for snippet in snippets {
                lines.append("- \(snippet.text)")
            }
        }

        return lines
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func copyText(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    /// Lifts the shown picture's subject out (Vision) and keeps it as one more picture of
    /// this save: a PNG in the save's media folder next to its file, shown in the detail
    /// view at once. Nothing happens when Vision finds no subject.
    private func saveCutout() {
        guard let data = primaryImage?.data else { return }
        Task { @MainActor in
            guard let png = await Task.detached(priority: .userInitiated, operation: { ImageInsights.cutout(data) }).value else { return }
            let (w, h) = CaptureService.imageDimensions(data: png)
            let img = ItemImage(data: png, source: "cutout", isPrimary: false, width: w, height: h, label: "cutout", role: ItemImageRole.gallery.rawValue)
            context.insert(img)
            img.item = item
            if item.images == nil { item.images = [] }
            item.images?.append(img)
            item.updatedAt = .now
            try? context.save()
            DetailViewState.shared.id = img.persistentModelID
        }
    }

    private func copyImage(_ data: Data) {
        #if os(macOS)
        guard let image = NSImage(data: data) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        #else
        guard let image = UIImage(data: data) else { return }
        UIPasteboard.general.image = image
        #endif
    }

    private static let exportDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    private static func imageExportType(for data: Data) -> UTType {
        if data.starts(with: [0xFF, 0xD8, 0xFF]) { return .jpeg }
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return .png }
        return .png
    }

    private static func imageExportExtension(for data: Data) -> String {
        imageExportType(for: data) == .jpeg ? "jpg" : "png"
    }

    // MARK: - Helpers

    static func platformImage(_ data: Data, cacheKey: String? = nil) -> Image? {
        if let cacheKey,
           let cached = CoverImageCache.platformImage(data: data, cacheKey: cacheKey) {
            #if os(macOS)
            return Image(nsImage: cached)
            #else
            return Image(uiImage: cached)
            #endif
        }
        #if os(macOS)
        if let ns = NSImage(data: data) { return Image(nsImage: ns) }
        #else
        if let ui = UIImage(data: data) { return Image(uiImage: ui) }
        #endif
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        #if os(macOS)
        return Image(decorative: cg, scale: 2, orientation: .up)
        #else
        return Image(uiImage: UIImage(cgImage: cg))
        #endif
    }

    /// A colour tag's swatch (the shared names in `ColourNames`), or nil for other names.
    static func namedColor(_ name: String) -> Color? {
        ColourNames.hex(for: name).map { Color(hex: $0) }
    }
}

// MARK: - Export documents

private struct MarkdownExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        if let data = configuration.file.regularFileContents {
            text = String(decoding: data, as: UTF8.self)
        } else {
            text = ""
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

private struct ImageExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.png, .jpeg, .data] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        if let contents = configuration.file.regularFileContents {
            data = contents
        } else {
            data = Data()
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct ZipExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.zip] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        if let contents = configuration.file.regularFileContents {
            data = contents
        } else {
            data = Data()
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

#Preview {
    ItemCardView(item: SeedData.sampleItem)
        .frame(width: 220)
        .padding()
        .background(Color(hex: "#111110"))
        .environment(\.appTheme, AppTheme(mode: .dark, accent: .amber))
}

extension View {
    /// `transform` applied only when `on`.
    @ViewBuilder func when<V: View>(_ on: Bool, _ transform: (Self) -> V) -> some View {
        if on { transform(self) } else { self }
    }
}
