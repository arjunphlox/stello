import CoreGraphics
import Foundation
import ImageIO
import QuickLookThumbnailing
import SwiftData
#if canImport(SwiftDraw) && !SENAPSO_SHARE_EXTENSION
import SwiftDraw   // the app only; the share extension shares this file without it
#endif
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@Model
final class ItemImage {
    @Attribute(.externalStorage) var data: Data?
    var source: String = "og"
    var isPrimary: Bool = false
    var width: Int?
    var height: Int?
    var label: String?
    /// `cover`, `specimen`, `graphic`, `gallery`, or `preview`.
    var role: String = "cover"
    /// Where the image came from. `data` may be a small thumbnail of this.
    var sourceURL: String?
    /// Waiting for the import's cover pass. With no `sourceURL`, the pass reads the
    /// item's page to find one.
    var coverPending: Bool = false
    /// Where the web copy keeps these bytes (`/img/<key>` on the Senapso Worker), once
    /// the sync bridge has uploaded them or matched them to an existing R2 image.
    var remotePath: String?

    var item: Item?

    init(
        data: Data? = nil,
        source: String = "og",
        isPrimary: Bool = false,
        width: Int? = nil,
        height: Int? = nil,
        label: String? = nil,
        role: String = "cover"
    ) {
        self.data = data
        self.source = source
        self.isPrimary = isPrimary
        self.width = width
        self.height = height
        self.label = label
        self.role = role
    }
}

extension ItemImage {
    /// Non-empty bytes that decode to a platform bitmap (guards external-storage faulting + corrupt rows).
    var hasRenderableCoverData: Bool { renderableByteCount != nil }

    /// Byte count of renderable cover bytes, or nil when there are none. Cards ask this
    /// on every render: reading `data` loads the file from disk and the decode check
    /// can decode the whole image, all on the main thread, so a yes is remembered.
    /// (A no stays cheap to recompute: a missing image has no file to read.)
    var renderableByteCount: Int? {
        let id = persistentModelID
        if let known = Self.renderableBytes[id] { return known }
        if Self.notRenderable.contains(id) { return nil }
        guard let data, !data.isEmpty else { return nil }
        // Import thumbnails were decoded when written.
        guard sourceURL != nil || CoverImageDecoder.canDecode(data) else { return nil }
        Self.renderableBytes[id] = data.count
        return data.count
    }

    /// Forget the remembered answer after this image's bytes change in place.
    func forgetRenderableBytes() {
        Self.renderableBytes[persistentModelID] = nil
        Self.notRenderable.remove(persistentModelID)
    }

    private static var renderableBytes: [PersistentIdentifier: Int] = [:]
    /// Images a background reader found with bytes that can't be drawn, so the main
    /// thread never loads those files just to learn the same.
    private static var notRenderable: Set<PersistentIdentifier> = []

    static func noteNotRenderable(_ id: PersistentIdentifier) {
        if renderableBytes[id] == nil { notRenderable.insert(id) }
    }

    /// A background reader that already loaded the bytes (the calendar's cover
    /// prefetch) records the answer, so the card never reads the file on the main thread.
    static func noteRenderableBytes(_ count: Int, for id: PersistentIdentifier) {
        renderableBytes[id] = count
    }
}

extension Item {
    /// Best cover for card/detail rendering — prefers primary images with renderable bytes.
    var coverImage: ItemImage? {
        let imgs = images ?? []
        if let primary = imgs.first(where: { $0.isPrimary && $0.hasRenderableCoverData }) { return primary }
        if let any = imgs.first(where: \.hasRenderableCoverData) { return any }
        return imgs.first(where: \.isPrimary) ?? imgs.first
    }

    var hasRenderableCover: Bool { coverImage?.hasRenderableCoverData == true }

    /// The value `coverAspect` should hold. Matches how `ItemCardView` sizes its cover.
    var renderedCoverAspect: Double {
        guard let cover = coverImage, cover.hasRenderableCoverData else {
            // Drawn from the folder's cover file (`FolderCovers`): keep the file's shape.
            guard FolderCovers.shared.has(id) else { return 0 }
            if let cover = coverImage, let w = cover.width, let h = cover.height, w > 0, h > 0 { return Double(w) / Double(h) }
            return coverAspect > 0 ? coverAspect : 1200.0 / 630.0
        }
        if let width = cover.width, let height = cover.height, width > 0, height > 0 {
            return Double(width) / Double(height)
        }
        return 1200.0 / 630.0
    }

    func refreshCoverAspect() {
        let aspect = renderedCoverAspect
        if coverAspect != aspect { coverAspect = aspect }
    }
}

/// Item id → its cover file in a folder. Cards draw pictures straight from the folder,
/// like Files does, instead of waiting for the bytes to be copied into the library
/// (Dec 6 2026: copying them on an iPad held the main thread for minutes). Filled by
/// `FolderSources.rebuildLookup`; read off the main thread by the cover decoders.
nonisolated final class FolderCovers: @unchecked Sendable {
    static let shared = FolderCovers()
    private let lock = NSLock()
    private var map: [UUID: URL] = [:]

    func url(for id: UUID) -> URL? { lock.withLock { map[id] } }
    func has(_ id: UUID) -> Bool { url(for: id) != nil }
    func all() -> [UUID: URL] { lock.withLock { map } }
    func replace(_ new: [UUID: URL]) {
        lock.withLock { map = new }
        bringHereOnce()
    }

    // MARK: Bringing the covers to this device

    private var asked = false

    /// Once per launch, off the main thread: asks iCloud to bring every cover file to this
    /// device, so a card scrolled into view finds its picture already here (like a Files
    /// folder that has been opened), not a download started only when it shows.
    private func bringHereOnce() {
        let urls: [URL]? = lock.withLock {
            guard !asked, !map.isEmpty else { return nil }
            asked = true
            return Array(map.values)
        }
        guard let urls else { return }
        Task.detached(priority: .utility) {
            var away = 0
            for url in urls where !Self.isLocal(url) {
                away += 1
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            }
            FolderCovers.shared.noteStart(covers: urls.count, notHere: away)
        }
    }

    // MARK: What happened to the covers, for checking on a device

    private var counts = (local: 0, cloud: 0, none: 0)
    private var started = (covers: 0, notHere: 0)
    private var stalls = (count: 0, worst: 0)

    func note(local: Bool = false, cloud: Bool = false) {
        lock.withLock {
            if local { counts.local += 1 } else if cloud { counts.cloud += 1 } else { counts.none += 1 }
        }
    }

    /// Application Support/covers-last.txt, every 15 s for the first 3 minutes: how many
    /// cover files weren't on this device at launch, how many are still away, and how the
    /// cards' pictures came (from the file here, iCloud's thumbnail, or not yet).
    fileprivate func noteStart(covers: Int, notHere: Int) {
        lock.withLock { started = (covers, notHere) }
        // The main thread, while the person pans: how often it didn't answer for 100 ms.
        Task.detached(priority: .utility) {
            let until = ContinuousClock.now + .seconds(180)
            while ContinuousClock.now < until {
                let asked = ContinuousClock.now
                await MainActor.run { }
                let c = (ContinuousClock.now - asked).components
                let ms = Int(c.seconds) * 1_000 + Int(c.attoseconds / 1_000_000_000_000_000)
                FolderCovers.shared.lock.withLock {
                    if ms >= 100 { FolderCovers.shared.stalls.count += 1 }
                    FolderCovers.shared.stalls.worst = max(FolderCovers.shared.stalls.worst, ms)
                }
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
        Task.detached(priority: .utility) {
            for _ in 0..<12 {
                try? await Task.sleep(for: .seconds(15))
                let urls = FolderCovers.shared.all().values
                let still = urls.reduce(0) { $0 + (Self.isLocal($1) ? 0 : 1) }
                let (c, st, stall) = FolderCovers.shared.lock.withLock {
                    (FolderCovers.shared.counts, FolderCovers.shared.started, FolderCovers.shared.stalls)
                }
                let line = "\(ISO8601DateFormatter().string(from: .now)) covers=\(st.covers) away_at_launch=\(st.notHere) away_now=\(still) drawn_from_file=\(c.local) drawn_from_icloud_thumb=\(c.cloud) not_drawn=\(c.none) main_stalls_over_100ms=\(stall.count) worst_stall_ms=\(stall.worst)\n"
                guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
                let url = dir.appendingPathComponent("covers-last.txt")
                if let h = try? FileHandle(forWritingTo: url), (try? h.seekToEnd()) ?? 0 < 100_000 {
                    h.write(Data(line.utf8)); try? h.close()
                } else {
                    try? line.write(to: url, atomically: true, encoding: .utf8)
                }
            }
        }
    }

    /// The base cache key of an item's folder cover (`CoverImageCache`).
    static func key(_ id: UUID) -> String { "\(id.uuidString)-file" }

    /// The file is on this device (not waiting for iCloud).
    static func isLocal(_ url: URL) -> Bool {
        let v = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
        if v?.isUbiquitousItem == true, let s = v?.ubiquitousItemDownloadingStatus, s != .current { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// iCloud's own thumbnail of a file not on this device yet (what Files shows), while
    /// the file itself is asked for.
    static func cloudThumbnail(_ url: URL, maxPixels: Int) async -> CGImage? {
        // A PDF or video item's own file: never downloaded whole just for its card (iCloud
        // and Quick Look give a thumbnail without it).
        // Same list as FolderIngest.fileType (not called here: the Share Extension compiles
        // this file without FolderIngest).
        if !["pdf", "mp4", "mov", "m4v"].contains(url.pathExtension.lowercased()) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
        // Quick Look fills an SVG's see-through parts with white: wait for the file.
        if url.pathExtension.lowercased() == "svg" { return nil }
        let side = CGFloat(maxPixels)
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                   scale: 1, representationTypes: .thumbnail)
        guard let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else { return nil }
        return rep.cgImage
    }
}

/// Shared cover decode check for persistence tests and card rendering.
nonisolated enum CoverImageDecoder {
    static func canDecode(_ data: Data) -> Bool {
        guard !data.isEmpty else { return false }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetStatus(source) == .statusComplete
            || CGImageSourceCreateImageAtIndex(source, 0, nil) != nil
    }
}

/// Decoded grid thumbnails — avoids re-decoding full cover bytes on every masonry layout pass.
enum CoverImageCache {
    #if os(macOS)
    typealias PlatformImage = NSImage
    #else
    typealias PlatformImage = UIImage
    #endif

    private final class CacheBox: NSObject {
        let image: PlatformImage
        init(_ image: PlatformImage) { self.image = image }
    }

    private static let cache: NSCache<NSString, CacheBox> = {
        let c = NSCache<NSString, CacheBox>()
        c.countLimit = 100
        c.totalCostLimit = 24 * 1024 * 1024
        return c
    }()

    private final class DecodedBox: NSObject, @unchecked Sendable {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    /// Decoded bitmaps for grid cards. Cost is decoded bytes, so the limit is real memory.
    /// 64 MB holds a few screens of display-size covers; scrolling back past that
    /// re-decodes off the main thread.
    nonisolated private static let decoded: NSCache<NSString, DecodedBox> = {
        let cache = NSCache<NSString, DecodedBox>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()

    /// Empties both caches when the system reports memory pressure. Installed at launch.
    static let watchMemoryPressure: DispatchSourceMemoryPressure = {
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { purge() } }
        source.resume()
        return source
    }()

    static func purge() {
        decoded.removeAllObjects()
        largest.removeAllObjects()
        cache.removeAllObjects()
    }

    private final class SizedBox: NSObject, @unchecked Sendable {
        let image: CGImage
        let maxPixels: Int
        init(_ image: CGImage, maxPixels: Int) { self.image = image; self.maxPixels = maxPixels }
    }

    /// The largest bitmap decoded for each cover (keyed without the size), so a card
    /// that changes width (the detail panel opening, a pinch) keeps drawing its cover
    /// instead of blanking while the new size decodes, and a narrower card reuses it.
    nonisolated private static let largest: NSCache<NSString, SizedBox> = {
        let cache = NSCache<NSString, SizedBox>()
        cache.totalCostLimit = 64 * 1024 * 1024
        return cache
    }()

    nonisolated static func anyDecodedImage(forCover base: String) -> CGImage? {
        largest.object(forKey: base as NSString)?.image
    }

    /// Long side the largest bitmap in memory for this cover was decoded for, if any.
    nonisolated static func largestPixels(forCover base: String) -> Int? {
        largest.object(forKey: base as NSString)?.maxPixels
    }

    /// Long side in pixels for a cover shown `columnWidth` points wide: enough to fill
    /// the card at this scale, rounded up to steps of 200, at most 1200.
    nonisolated static func decodePixels(columnWidth: CGFloat, scale: CGFloat, aspect: CGFloat) -> Int {
        guard columnWidth > 0, scale > 0, aspect > 0 else { return 1200 }
        let long = columnWidth * scale * max(1, 1 / aspect)
        let stepped = Int((long / 200).rounded(.up)) * 200
        return min(max(stepped, 200), 1200)
    }

    /// Long side in pixels for a cover drawn exactly `width` points wide (the calendar,
    /// which zooms freely): no 200 px steps, so a small card never holds a big bitmap.
    nonisolated static func exactPixels(width: CGFloat, scale: CGFloat, aspect: CGFloat, cap: Int = 1200) -> Int {
        guard width > 0, scale > 0, aspect > 0 else { return cap }
        let long = width * scale * max(1, 1 / aspect)
        let stepped = Int((long / 20).rounded(.up)) * 20
        return min(max(stepped, 40), cap)
    }

    nonisolated static func decodedImage(forKey key: String) -> CGImage? {
        decoded.object(forKey: key as NSString)?.image
    }

    /// Decodes off the main thread and keeps the bitmap, ready to draw. nil if the bytes
    /// aren't a readable image.
    /// Pixel size from the image header (orientation applied), without decoding pixels.
    nonisolated static func pixelSize(of data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else { return nil }
        // EXIF orientations 5–8 swap width and height.
        if let o = props[kCGImagePropertyOrientation] as? Int, (5...8).contains(o) { return (h, w) }
        return (w, h)
    }

    /// A bitmap already in memory for this size (or a bigger one of the same cover),
    /// without touching the cover's bytes.
    nonisolated static func reusable(key: String, maxPixels: Int, cover base: String?) -> CGImage? {
        if let cached = decodedImage(forKey: key) { return cached }
        guard let base, let big = largest.object(forKey: base as NSString), big.maxPixels >= maxPixels else { return nil }
        decoded.setObject(DecodedBox(big.image), forKey: key as NSString, cost: big.image.bytesPerRow * big.image.height)
        return big.image
    }

    /// A copy that owns its pixels. An ImageIO thumbnail can keep its source (the whole
    /// cover file's bytes) alive for as long as the bitmap is cached; the 10k calendar
    /// check found ~180 MB of cover files held that way.
    nonisolated static func ownPixels(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 0, h > 0, let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return image }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        if hasAlpha(image) { addBackdropIfLight(ctx, width: w, height: h) }
        return ctx.makeImage() ?? image
    }

    nonisolated private static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: return true
        }
    }

    /// The card backdrop behind see-through pictures (Arjun picked option A, 2026-12-06).
    nonisolated static let backdrop = CGColor(srgbRed: 0x1d / 255, green: 0x1d / 255, blue: 0x1f / 255, alpha: 1)

    /// A light picture with see-through parts (such as a white logo on nothing) gets a
    /// dark backdrop, so it doesn't vanish into the light card. Every other picture is
    /// left as it is. `ctx` holds premultiplied BGRA pixels (`ownPixels`).
    nonisolated static func addBackdropIfLight(_ ctx: CGContext, width w: Int, height h: Int) {
        guard let base = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return }
        let row = ctx.bytesPerRow
        let step = max(1, Int((Double(w * h) / 4096).squareRoot()))   // ~4k samples
        var samples = 0, clear = 0, solid = 0
        var light = 0.0
        for y in stride(from: 0, to: h, by: step) {
            for x in stride(from: 0, to: w, by: step) {
                let p = base + y * row + x * 4                  // B G R A
                let a = Int(p[3])
                samples += 1
                if a < 128 { clear += 1; continue }
                solid += 1
                let r = Double(p[2]), g = Double(p[1]), b = Double(p[0])
                light += (0.2126 * r + 0.7152 * g + 0.0722 * b) / Double(a)   // unpremultiplied, 0...1
            }
        }
        guard samples > 0, solid > 0,
              Double(clear) / Double(samples) >= 0.1,
              light / Double(solid) >= 0.8 else { return }
        ctx.saveGState()
        ctx.setBlendMode(.destinationOver)                      // paints behind what's there
        ctx.setFillColor(backdrop)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
    }

    /// An SVG cover drawn at `maxPixels` on its long side. ImageIO can't read SVG, and
    /// Quick Look's thumbnail fills the see-through parts with white, so white logos
    /// came out blank. SwiftDraw draws it with them kept; then the backdrop rule applies.
    nonisolated static func svgThumbnail(_ url: URL, maxPixels: Int) -> CGImage? {
        guard url.pathExtension.lowercased() == "svg",
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return svgThumbnail(data: data, maxPixels: maxPixels)
    }

    nonisolated static func svgThumbnail(data: Data, maxPixels: Int) -> CGImage? {
        #if canImport(SwiftDraw) && !SENAPSO_SHARE_EXTENSION
        guard let svg = SVG(data: data), svg.size.width > 0, svg.size.height > 0 else { return nil }
        let k = CGFloat(maxPixels) / max(svg.size.width, svg.size.height)
        let w = max(1, Int((svg.size.width * k).rounded())), h = max(1, Int((svg.size.height * k).rounded()))
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))                    // SVG's y runs down
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(svg, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: 1, y: -1)
        ctx.translateBy(x: 0, y: -CGFloat(h))
        addBackdropIfLight(ctx, width: w, height: h)
        return ctx.makeImage()
        #else
        return nil
        #endif
    }

    nonisolated static func decode(_ data: Data, key: String, maxPixels: Int = 1200, cover base: String? = nil) async -> CGImage? {
        if let reused = reusable(key: key, maxPixels: maxPixels, cover: base) { return reused }
        let image = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            ]
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return svgThumbnail(data: data, maxPixels: maxPixels)
            }
            return ownPixels(thumb)
        }.value
        if let image { keep(image, key: key, maxPixels: maxPixels, cover: base) }
        return image
    }

    nonisolated private static func keep(_ image: CGImage, key: String, maxPixels: Int, cover base: String?) {
        let cost = image.bytesPerRow * image.height
        decoded.setObject(DecodedBox(image), forKey: key as NSString, cost: cost)
        if let base, (largest.object(forKey: base as NSString)?.maxPixels ?? 0) < maxPixels {
            largest.setObject(SizedBox(image, maxPixels: maxPixels), forKey: base as NSString, cost: cost)
        }
    }

    /// `decode`, reading a cover file in a folder (`FolderCovers`) instead of stored bytes:
    /// ImageIO reads only what the thumbnail needs. A file iCloud hasn't brought here yet
    /// shows iCloud's thumbnail; nil when there is none yet (try again later).
    nonisolated static func decodeFile(_ url: URL, key: String, maxPixels: Int, cover base: String?) async -> CGImage? {
        if let reused = reusable(key: key, maxPixels: maxPixels, cover: base) { return reused }
        var image = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            fileThumbnail(url, maxPixels: maxPixels)
        }.value
        if image != nil { FolderCovers.shared.note(local: true) } else {
            image = await FolderCovers.cloudThumbnail(url, maxPixels: maxPixels).flatMap(ownPixels)
            FolderCovers.shared.note(cloud: image != nil)
        }
        if let image { keep(image, key: key, maxPixels: maxPixels, cover: base) }
        return image
    }

    /// A thumbnail of a cover file on this device, made where it's called (off the main thread).
    nonisolated static func fileThumbnail(_ url: URL, maxPixels: Int) -> CGImage? {
        guard FolderCovers.isLocal(url) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return autoreleasepool {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return svgThumbnail(url, maxPixels: maxPixels)
            }
            return ownPixels(thumb)
        }
    }

    static func platformImage(data: Data, cacheKey: String) -> PlatformImage? {
        let key = cacheKey as NSString
        if let cached = cache.object(forKey: key)?.image { return cached }
        #if os(macOS)
        guard let image = NSImage(data: data) else { return nil }
        #else
        guard let image = UIImage(data: data) else { return nil }
        #endif
        cache.setObject(CacheBox(image), forKey: key, cost: data.count)
        return image
    }
}
