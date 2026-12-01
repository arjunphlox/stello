import Foundation
import ImageIO
import SwiftData
import UniformTypeIdentifiers
import WidgetKit
import os

/// Keeps the widgets' cache (`WidgetSnapshot`) in step with the library: "On this day"
/// picks for today and the next two weeks, the canvases kept on this device, and small
/// thumbnails for both. Runs off the main thread, a minute after changes settle, when
/// the app goes to the background, and once at launch. Widgets reload only when the
/// cache really changed.
@MainActor
final class WidgetCacheWriter {
    static let shared = WidgetCacheWriter()

    private var container: ModelContainer?
    private var debounce: Task<Void, Never>?
    private var running = false
    private var again = false
    nonisolated private static let log = Logger(subsystem: "com.arjunphlox.Stello", category: "widgets")

    func start(container: ModelContainer) {
        guard self.container == nil, !Self.isFixtureRun else { return }
        self.container = container
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { WidgetCacheWriter.shared.poke() }
        }
        schedule(after: .seconds(5))
    }

    /// Screenshot runs and tests use a throwaway library: never let it reach the real widgets.
    private static var isFixtureRun: Bool {
        let info = ProcessInfo.processInfo
        return info.arguments.contains(where: { $0.hasPrefix("-screenshot") })
            || info.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Something changed: write again once things settle.
    func poke() { schedule(after: .seconds(60)) }

    /// The app is leaving the screen: write now, so the widgets match what you just saw.
    func flush() { schedule(after: .zero) }

    private func schedule(after delay: Duration) {
        guard container != nil else { return }
        debounce?.cancel()
        debounce = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            await self?.run()
        }
    }

    private func run() async {
        guard let container else { return }
        if running { again = true; return }
        running = true
        defer { running = false }
        repeat {
            again = false
            let docs = CanvasStore.storedDocs()
            let order = CanvasStore.shared.canvases.map { ($0.id, $0.name) }
            let open = CanvasStore.shared.currentID
            let changed = await Task.detached(priority: .utility) {
                Self.write(container: container, docs: docs, order: order, open: open, now: .now)
            }.value
            if changed { WidgetCenter.shared.reloadAllTimelines() }
        } while again
    }

    // MARK: - Building the cache

    /// Builds and writes the cache. Returns true when the widgets have something new.
    nonisolated static func write(container: ModelContainer, docs: [String: CanvasDoc],
                                  order: [(String, String)], open: String, now: Date) -> Bool {
        guard let folder = WidgetCache.folder, let thumbs = WidgetCache.thumbsFolder,
              let url = WidgetCache.snapshotURL else { return false }
        try? FileManager.default.createDirectory(at: thumbs, withIntermediateDirectories: true)
        let ctx = ModelContext(container)
        ctx.autosaveEnabled = false

        // Only the fields the picks need, for the whole library.
        var light = FetchDescriptor<Item>()
        light.propertiesToFetch = [\.slug, \.addedAt, \.coverAspect]
        let all = ((try? ctx.fetch(light)) ?? []).map {
            OnThisDay.Candidate(slug: $0.slug, addedAt: $0.addedAt, hasCover: $0.coverAspect > 0)
        }

        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        var picks: [(String, [String], Bool)] = []
        for offset in 0...WidgetCache.daysAhead {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            let p = OnThisDay.pick(all, day: day, calendar: cal)
            picks.append((WidgetCache.dayKey(day, calendar: cal), p.slugs, p.near))
        }

        // Canvases: the open one first, then the menu's order, then any other kept here.
        var ids = [open] + order.map(\.0) + docs.keys.sorted()
        var seen = Set<String>()
        ids = ids.filter { docs[$0] != nil && seen.insert($0).inserted }
        let names = Dictionary(order, uniquingKeysWith: { a, _ in a })
        var canvasCards: [String: [CanvasDoc.Card]] = [:]
        for id in ids {
            let cards = docs[id]?.cards ?? []
            canvasCards[id] = nearestCentre(cards, cap: WidgetCache.canvasCardCap)
        }

        // Full rows for just the items the widgets show.
        var needed = Set(picks.flatMap(\.1))
        for cards in canvasCards.values { needed.formUnion(cards.map(\.slug)) }
        let wanted = Array(needed)
        var full = FetchDescriptor<Item>(predicate: #Predicate { wanted.contains($0.slug) })
        full.relationshipKeyPathsForPrefetching = [\.images]
        var bySlug: [String: Item] = [:]
        for item in (try? ctx.fetch(full)) ?? [] where bySlug[item.slug] == nil { bySlug[item.slug] = item }

        var used = Set<String>()
        var thumbAspect: [String: Double] = [:]
        func thumb(for item: Item) -> String? {
            // Primary picture first, then any other with bytes (as the card picks its cover).
            let images = item.images ?? []
            for image in images.filter(\.isPrimary) + images.filter({ !$0.isPrimary }) {
                guard let data = image.data, !data.isEmpty else { continue }
                let name = safeName(item.slug) + "-" + String(format: "%08x", stableHash(data)) + ".jpg"
                if thumbAspect[name] == nil {
                    let file = thumbs.appending(path: name)
                    if FileManager.default.fileExists(atPath: file.path), let a = pixelAspect(file) {
                        thumbAspect[name] = a
                    } else if let a = writeThumb(data, to: file) {
                        thumbAspect[name] = a
                    } else {
                        continue   // bytes that can't be drawn: try the next picture
                    }
                }
                used.insert(name)
                return name
            }
            return nil
        }

        var days: [String: WidgetSnapshot.Day] = [:]
        for (key, slugs, near) in picks {
            let entries: [WidgetSnapshot.Entry] = slugs.compactMap { slug in
                guard let item = bySlug[slug] else { return nil }
                let t = thumb(for: item)
                return .init(slug: slug, title: item.title, domain: item.domain, kind: item.kind,
                             addedAt: item.addedAt, thumb: t, aspect: t.flatMap { thumbAspect[$0] } ?? 0)
            }
            days[key] = .init(entries: entries, near: near)
        }

        let width = 274.0   // CanvasMetrics.cardWidth
        let canvases: [WidgetSnapshot.Canvas] = ids.map { id in
            let doc = docs[id]
            let cards: [WidgetSnapshot.Canvas.Card] = (canvasCards[id] ?? []).compactMap { card in
                guard let item = bySlug[card.slug] else { return nil }
                let t = thumb(for: item)
                let aspect = t.flatMap { thumbAspect[$0] } ?? 0
                let h = aspect > 0 ? width / aspect : width * 0.6
                return .init(slug: card.slug, title: item.title, x: card.x, y: card.y, w: width, h: h, thumb: t)
            }
            let name = doc?.name.isEmpty == false ? doc!.name : (names[id] ?? "Untitled canvas")
            return .init(id: id, name: name, cards: cards, total: doc?.cards.count ?? cards.count)
        }

        // Drop thumbnails nothing uses any more.
        if let files = try? FileManager.default.contentsOfDirectory(atPath: thumbs.path) {
            for f in files where !used.contains(f) { try? FileManager.default.removeItem(at: thumbs.appending(path: f)) }
        }

        let old = WidgetCache.read()
        var snap = WidgetSnapshot(generatedAt: now, days: days, canvases: canvases)
        if let old, old.days == snap.days, old.canvases == snap.canvases {
            // Same content: keep the file, unless a new day needs picking soon.
            if WidgetCache.dayKey(old.generatedAt, calendar: cal) == WidgetCache.dayKey(now, calendar: cal) { return false }
        }
        snap.generatedAt = now
        guard let data = try? WidgetCache.encoder.encode(snap) else { return false }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do { try data.write(to: url, options: .atomic) } catch {
            log.error("widget cache write failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
        return true
    }

    /// Up to `cap` cards, those nearest the middle of the canvas, so the widget shows its heart.
    nonisolated static func nearestCentre(_ cards: [CanvasDoc.Card], cap: Int) -> [CanvasDoc.Card] {
        guard cards.count > cap else { return cards }
        let cx = cards.map(\.x).reduce(0, +) / Double(cards.count)
        let cy = cards.map(\.y).reduce(0, +) / Double(cards.count)
        return Array(cards.sorted { hypot($0.x - cx, $0.y - cy) < hypot($1.x - cx, $1.y - cy) }.prefix(cap))
    }

    nonisolated private static func safeName(_ slug: String) -> String {
        let s = String(slug.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }.prefix(60))
        return s.isEmpty ? "item" : s
    }

    /// FNV-1a over the bytes' length and a sample, so a changed cover gets a new file name.
    nonisolated private static func stableHash(_ data: Data) -> UInt32 {
        var h: UInt32 = 2166136261
        func mix(_ b: UInt8) { h ^= UInt32(b); h = h &* 16777619 }
        withUnsafeBytes(of: UInt64(data.count).littleEndian) { $0.forEach(mix) }
        let step = max(1, data.count / 4096)
        var i = 0
        data.withUnsafeBytes { raw in
            while i < raw.count { mix(raw[i]); i += step }
        }
        return h
    }

    /// A small JPEG of the cover. Returns its width over height.
    nonisolated private static func writeThumb(_ data: Data, to file: URL) -> Double? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: WidgetCache.thumbPixels,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              image.width > 0, image.height > 0,
              let dest = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return Double(image.width) / Double(image.height)
    }

    nonisolated private static func pixelAspect(_ file: URL) -> Double? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Double, let h = props[kCGImagePropertyPixelHeight] as? Double,
              h > 0 else { return nil }
        return w / h
    }
}
