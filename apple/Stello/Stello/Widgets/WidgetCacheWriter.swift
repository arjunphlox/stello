import Foundation
import ImageIO
import SwiftData
import UniformTypeIdentifiers
import WidgetKit
import os

/// Keeps the widget's cache (`WidgetSnapshot`) in step with the library: a daily mix of
/// pictures for All, the pictures on each saved view (this device's copies plus the server's), and their thumbnails.
/// Runs off the main thread, a minute after changes settle, when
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
            let open = CanvasStore.shared.currentID
            var docs = CanvasStore.storedDocs()
            var order = CanvasStore.shared.canvases.map { ($0.id, $0.name) }
            // Views never opened on this device live only on the server: fetch those too.
            let (server, names) = await serverDocs()
            for (id, doc) in server where id != open || docs[id] == nil { docs[id] = doc }
            order += names.filter { n in !order.contains { $0.0 == n.0 } }
            let changed = await Task.detached(priority: .utility) {
                Self.write(container: container, docs: docs, order: order, open: open, now: .now)
            }.value
            if changed { WidgetCenter.shared.reloadAllTimelines() }
        } while again
    }

    /// Server copies of every saved view, by id, plus the server's names in its order.
    /// Fetches a view again only when its rev changed; offline keeps the last copies.
    private var fetched: [String: (rev: Int, doc: CanvasDoc)] = [:]
    private var fetchedNames: [(String, String)] = []

    private func serverDocs() async -> ([String: CanvasDoc], [(String, String)]) {
        if let api = CanvasAPI.current, let list = try? await api.list() {
            var next: [String: (rev: Int, doc: CanvasDoc)] = [:]
            for s in list where !s.id.hasPrefix("local-") {
                if let old = fetched[s.id], old.rev == s.rev {
                    next[s.id] = old
                } else if let project = try? await api.get(s.id), let doc = project.doc {
                    next[s.id] = (project.rev, doc)
                }
            }
            fetched = next
            fetchedNames = list.compactMap { s in s.name.map { (s.id, $0) } }
        }
        return (fetched.mapValues(\.doc), fetchedNames)
    }

    // MARK: - Building the cache

    /// Builds and writes the cache. Returns true when the widget has something new.
    nonisolated static func write(container: ModelContainer, docs: [String: CanvasDoc],
                                  order: [(String, String)], open: String, now: Date) -> Bool {
        guard let folder = WidgetCache.folder, let thumbs = WidgetCache.thumbsFolder,
              let url = WidgetCache.snapshotURL else { return false }
        try? FileManager.default.createDirectory(at: thumbs, withIntermediateDirectories: true)
        let ctx = ModelContext(container)
        ctx.autosaveEnabled = false
        let day = WidgetCache.dayKey(now)
        let cap = WidgetCache.picturesPerView

        // All: only the fields the mix needs, for the whole library.
        var light = FetchDescriptor<Item>()
        light.propertiesToFetch = [\.slug, \.coverAspect]
        let rows = (try? ctx.fetch(light)) ?? []
        let withPictures = rows.filter { $0.coverAspect > 0 }.map(\.slug)
        // A few spare in case some pictures can't be drawn.
        let allMix = WidgetPictures.dailyMix(withPictures, day: day, limit: cap + 10)

        // Canvases: the open one first, then the menu's order, then any other kept here.
        var ids = [open] + order.map(\.0) + docs.keys.sorted()
        var seen = Set<String>()
        ids = ids.filter { docs[$0] != nil && seen.insert($0).inserted }
        let names = Dictionary(order, uniquingKeysWith: { a, _ in a })
        var canvasOrder: [String: [String]] = [:]
        for id in ids {
            canvasOrder[id] = WidgetPictures.shuffled((docs[id]?.cards ?? []).map(\.slug), seed: id + "|" + day)
        }

        // Full rows for just the saves the widget shows.
        var needed = Set(allMix)
        for slugs in canvasOrder.values { needed.formUnion(slugs) }
        let wanted = Array(needed)
        var full = FetchDescriptor<Item>(predicate: #Predicate { wanted.contains($0.slug) })
        full.relationshipKeyPathsForPrefetching = [\.images]
        var bySlug: [String: Item] = [:]
        for item in (try? ctx.fetch(full)) ?? [] where bySlug[item.slug] == nil { bySlug[item.slug] = item }

        var used = Set<String>()
        var thumbAspect: [String: Double] = [:]
        func picture(_ slug: String) -> WidgetSnapshot.Picture? {
            guard let item = bySlug[slug] else { return nil }
            // Primary picture first, then any other with bytes (as the card picks its cover).
            let images = item.images ?? []
            for image in images.filter(\.isPrimary) + images.filter({ !$0.isPrimary }) {
                guard let data = image.data, !data.isEmpty else { continue }
                let name = safeName(slug) + "-" + String(format: "%08x", stableHash(data)) + ".jpg"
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
                return .init(slug: slug, title: item.title, thumb: name, aspect: thumbAspect[name] ?? 1)
            }
            return nil
        }
        func pictures(_ slugs: [String]) -> [WidgetSnapshot.Picture] {
            var out: [WidgetSnapshot.Picture] = []
            for slug in slugs where out.count < cap {
                if let p = picture(slug) { out.append(p) }
            }
            return out
        }

        var views = [WidgetSnapshot.View(id: WidgetCache.allViewID, name: "All",
                                         pictures: pictures(allMix), total: rows.count)]
        for id in ids {
            let doc = docs[id]
            let name = doc?.name.isEmpty == false ? doc!.name : (names[id] ?? "Untitled canvas")
            views.append(.init(id: id, name: name, pictures: pictures(canvasOrder[id] ?? []), total: doc?.cards.count ?? 0))
        }

        // Drop thumbnails nothing uses any more.
        if let files = try? FileManager.default.contentsOfDirectory(atPath: thumbs.path) {
            for f in files where !used.contains(f) { try? FileManager.default.removeItem(at: thumbs.appending(path: f)) }
        }

        if let old = WidgetCache.read(), old.views == views { return false }
        let snap = WidgetSnapshot(generatedAt: now, views: views)
        guard let data = try? WidgetCache.encoder.encode(snap) else { return false }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do { try data.write(to: url, options: .atomic) } catch {
            log.error("widget cache write failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
        return true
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
