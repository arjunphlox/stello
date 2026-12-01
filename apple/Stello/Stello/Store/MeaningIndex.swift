import Accelerate
import Foundation
import NaturalLanguage
import SwiftData

/// Meaning fingerprints: one short vector per item from Apple's on-device sentence
/// embedding (NaturalLanguage), so search and the canvas can find items that mean the
/// same thing without sharing a word. Works offline; nothing leaves the device.
///
/// The vectors are a cache, not library data: they are rebuilt from the items (which
/// come from the user's folders) and never written into those folders. The cache file
/// sits in Caches and is dropped whenever the OS model changes.
actor MeaningStore {
    static let shared = MeaningStore()

    /// Search keeps an item when its score is at least this…
    static let minimumScore: Float = 0.50
    /// …and within this much of the best score for the query.
    static let bandBelowBest: Float = 0.08
    /// At most this many meaning hits per query.
    static let maxHits = 300

    private let embedding: NLEmbedding?
    private let revision: Int
    let dimension: Int
    /// False when this device has no sentence embedding for the language.
    nonisolated let isAvailable: Bool

    private var ids: [UUID] = []
    private var stamps: [Double] = []
    /// Row-major, `ids.count × dimension`, each row unit length (so dot product = cosine).
    private var vectors: [Float] = []
    private var row: [UUID: Int] = [:]

    private var fileURL: URL?
    private var cacheChosen = false
    private var unsavedChanges = 0

    init(language: NLLanguage = .english) {
        embedding = NLEmbedding.sentenceEmbedding(for: language)
        revision = NLEmbedding.currentSentenceEmbeddingRevision(for: language)
        dimension = embedding?.dimension ?? 0
        isAvailable = dimension > 0
    }

    var count: Int { ids.count }

    // MARK: - Cache file

    /// Points the store at the cache for one library store; nil (in-memory stores,
    /// screenshot runs) keeps vectors in memory only.
    func useCache(for storeURL: URL?) {
        guard !cacheChosen else { return }
        cacheChosen = true
        fileURL = storeURL.map(Self.cacheURL(for:))
        if let fileURL { load(from: fileURL) }
    }

    private static func cacheURL(for storeURL: URL) -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        // One cache per store, so a throwaway test store never touches the real one.
        var hash: UInt64 = 1469598103934665603
        for byte in storeURL.standardizedFileURL.path.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
        return caches.appendingPathComponent("stello-meaning-\(String(hash, radix: 36)).bin")
    }

    private static let magic: UInt32 = 0x534D_4931 // "SMI1"

    private func load(from url: URL) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count >= 16 else { return }
        data.withUnsafeBytes { raw in
            func u32(_ at: Int) -> UInt32 { raw.loadUnaligned(fromByteOffset: at, as: UInt32.self) }
            guard u32(0) == Self.magic, Int(u32(4)) == revision, Int(u32(8)) == dimension else { return }
            let n = Int(u32(12))
            let rowBytes = 16 + 8 + dimension * 4
            guard data.count == 16 + n * rowBytes else { return }
            ids.reserveCapacity(n); stamps.reserveCapacity(n); vectors.reserveCapacity(n * dimension)
            for i in 0..<n {
                let base = 16 + i * rowBytes
                let uuid = raw.loadUnaligned(fromByteOffset: base, as: uuid_t.self)
                let id = UUID(uuid: uuid)
                row[id] = ids.count
                ids.append(id)
                stamps.append(raw.loadUnaligned(fromByteOffset: base + 16, as: Double.self))
                for d in 0..<dimension {
                    vectors.append(raw.loadUnaligned(fromByteOffset: base + 24 + d * 4, as: Float.self))
                }
            }
        }
    }

    /// Writes the cache if anything changed since the last write.
    func saveIfNeeded() {
        guard unsavedChanges > 0, let fileURL else { return }
        var data = Data(capacity: 16 + ids.count * (24 + dimension * 4))
        func put<T>(_ value: T) { withUnsafeBytes(of: value) { data.append(contentsOf: $0) } }
        put(Self.magic); put(UInt32(revision)); put(UInt32(dimension)); put(UInt32(ids.count))
        for i in ids.indices {
            put(ids[i].uuid)
            put(stamps[i])
            vectors[(i * dimension)..<((i + 1) * dimension)].withUnsafeBytes { data.append(contentsOf: $0) }
        }
        try? data.write(to: fileURL, options: .atomic)
        unsavedChanges = 0
    }

    // MARK: - Building

    /// The items that have no fingerprint, or one made before their last edit.
    func stale(_ items: [(id: UUID, stamp: Date)]) -> Set<UUID> {
        Set(items.filter { item in
            guard let r = self.row[item.id] else { return true }
            return self.stamps[r] != item.stamp.timeIntervalSinceReferenceDate
        }.map(\.id))
    }

    /// Makes (or remakes) fingerprints for these items. Runs off the main thread.
    func update(_ sources: [MeaningSource]) {
        guard dimension > 0 else { return }
        for source in sources {
            // Too little text (a bare link with no summary) matches every query loosely.
            if source.isThin {
                if row[source.id] != nil { keepOnly(Set(ids).subtracting([source.id])) }
                continue
            }
            guard let v = vector(for: source.text) else { continue }
            let stamp = source.stamp.timeIntervalSinceReferenceDate
            if let r = row[source.id] {
                stamps[r] = stamp
                vectors.replaceSubrange((r * dimension)..<((r + 1) * dimension), with: v)
            } else {
                row[source.id] = ids.count
                ids.append(source.id)
                stamps.append(stamp)
                vectors.append(contentsOf: v)
            }
            unsavedChanges += 1
        }
    }

    /// Drops fingerprints of items that are gone.
    func keepOnly(_ live: Set<UUID>) {
        guard ids.contains(where: { !live.contains($0) }) else { return }
        var newIDs: [UUID] = [], newStamps: [Double] = [], newVectors: [Float] = []
        for i in ids.indices where live.contains(ids[i]) {
            newIDs.append(ids[i]); newStamps.append(stamps[i])
            newVectors.append(contentsOf: vectors[(i * dimension)..<((i + 1) * dimension)])
        }
        ids = newIDs; stamps = newStamps; vectors = newVectors
        row = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        unsavedChanges += 1
    }

    // MARK: - Reading

    /// Items that mean something close to `text`, with their scores (0…1).
    func search(_ text: String) -> [UUID: Float] {
        guard !ids.isEmpty, let q = vector(for: text) else { return [:] }
        let scores = scoresAgainst(q)
        guard let best = scores.max(), best >= Self.minimumScore else {
            #if DEBUG
            NSLog("MEANING query=%@ best=%.3f below minimum", text, scores.max() ?? -1)
            #endif
            return [:]
        }
        let floor = max(Self.minimumScore, best - Self.bandBelowBest)
        var hits: [(UUID, Float)] = []
        for (i, s) in scores.enumerated() where s >= floor { hits.append((ids[i], s)) }
        #if DEBUG
        NSLog("MEANING query=%@ best=%.3f floor=%.3f hits=%d of %d", text, best, floor, hits.count, ids.count)
        #endif
        if hits.count > Self.maxHits {
            hits.sort { $0.1 > $1.1 }
            hits.removeLast(hits.count - Self.maxHits)
        }
        return Dictionary(uniqueKeysWithValues: hits)
    }

    /// Cosine closeness between two items, or nil when either has no fingerprint.
    func closeness(_ a: UUID, _ b: UUID) -> Float? {
        guard let ra = row[a], let rb = row[b] else { return nil }
        return vectors.withUnsafeBufferPointer { p in
            vDSP.dot(UnsafeBufferPointer(rebasing: p[(ra * dimension)..<((ra + 1) * dimension)]),
                     UnsafeBufferPointer(rebasing: p[(rb * dimension)..<((rb + 1) * dimension)]))
        }
    }

    /// One score per stored item: a single matrix × vector product.
    private func scoresAgainst(_ q: [Float]) -> [Float] {
        let n = ids.count
        var out = [Float](repeating: 0, count: n)
        vectors.withUnsafeBufferPointer { m in
            q.withUnsafeBufferPointer { v in
                out.withUnsafeMutableBufferPointer { o in
                    // (n × d) · (d × 1) → n scores.
                    vDSP_mmul(m.baseAddress!, 1, v.baseAddress!, 1, o.baseAddress!, 1,
                              vDSP_Length(n), 1, vDSP_Length(dimension))
                }
            }
        }
        return out
    }

    private func vector(for text: String) -> [Float]? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let raw = embedding?.vector(for: trimmed), raw.count == dimension else { return nil }
        let v = raw.map(Float.init)
        let length = sqrt(vDSP.sumOfSquares(v))
        guard length > 0 else { return nil }
        return vDSP.divide(v, length)
    }
}

/// What a fingerprint is made from, copied off the main thread.
nonisolated struct MeaningSource: Sendable {
    let id: UUID
    let stamp: Date
    let text: String
    /// No summary and only a few tags: left out of meaning search.
    var isThin = false
}

extension MeaningSource {
    /// Title, summary, kind and tags: the words that say what an item is about.
    init(item: Item) {
        var parts = [item.title]
        if let summary = item.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty {
            parts.append(String(summary.prefix(400)))
        }
        if item.kind != ItemKind.link.rawValue { parts.append(item.kind) }
        let tags = item.tags.sorted { $0.weight > $1.weight }.prefix(16).map(\.name)
        if !tags.isEmpty { parts.append(tags.joined(separator: ", ")) }
        self.init(id: item.id, stamp: item.updatedAt, text: parts.joined(separator: ". "),
                  isThin: !WebLibraryImporter.hasSummary(item) && tags.count < 4)
    }
}

/// Keeps fingerprints up to date in the background: after launch, then every few
/// minutes. Never during an import or a folder read, and it pauses while you're using
/// the app (Mac) or between small batches (iPhone/iPad), so the grid stays smooth.
@MainActor
enum MeaningIndexer {
    private static var running = false
    static let batchSize = 50
    static let interval: Duration = .seconds(600)
    /// Posted on the main thread when fingerprints were added or changed, so an open
    /// search can run again (the first pass after launch fills the index gradually).
    static let didChange = Notification.Name("MeaningIndexer.didChange")

    /// Runs for the life of the app; call once from a background `.task`.
    static func run(container: ModelContainer) async {
        guard !running, MeaningStore.shared.isAvailable else { return }
        running = true
        defer { running = false }
        let storeURL = isThrowaway(container) ? nil : container.configurations.first?.url
        await MeaningStore.shared.useCache(for: storeURL)
        while !Task.isCancelled {
            await catchUp(container: container)
            try? await Task.sleep(for: interval)
        }
    }

    /// One pass over the library: fingerprints for new or edited items, drop deleted ones.
    static func catchUp(container: ModelContainer) async {
        var offset = 0
        var live = Set<UUID>()
        var pending: [MeaningSource] = []

        while !Task.isCancelled {
            while isBusy { try? await Task.sleep(for: .seconds(5)) }
            // A fresh context per page, so the pass never holds the whole library.
            let context = ModelContext(container)
            context.autosaveEnabled = false
            var descriptor = FetchDescriptor<Item>(sortBy: [SortDescriptor(\.addedAt, order: .reverse)])
            descriptor.fetchOffset = offset
            descriptor.fetchLimit = 200
            // A failed read ends the pass without touching the cache.
            guard let page = try? context.fetch(descriptor) else { return }
            if page.isEmpty { break }
            offset += page.count
            for item in page { live.insert(item.id) }
            let stale = await MeaningStore.shared.stale(page.map { (id: $0.id, stamp: $0.updatedAt) })
            pending.append(contentsOf: page.filter { stale.contains($0.id) }.map(MeaningSource.init(item:)))
            var changed = false
            while pending.count >= batchSize {
                await MeaningStore.shared.update(Array(pending.prefix(batchSize)))
                pending.removeFirst(batchSize)
                changed = true
                try? await Task.sleep(for: pause)
            }
            if changed { NotificationCenter.default.post(name: didChange, object: nil) }
        }
        if !pending.isEmpty { await MeaningStore.shared.update(pending) }
        if !Task.isCancelled { await MeaningStore.shared.keepOnly(live) }
        await MeaningStore.shared.saveIfNeeded()
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    private static var isBusy: Bool {
        WebLibraryImporter.shared.isRunning
            || FolderSources.shared.status.values.contains(.reading)
    }

    private static var pause: Duration {
        WebLibraryImporter.userIsActive ? .seconds(2) : .milliseconds(100)
    }

    /// Screenshot and scale runs use throwaway stores; their fingerprints stay in memory.
    private static func isThrowaway(_ container: ModelContainer) -> Bool {
        StelloStore.scaleCheckStoreActive
            || container.configurations.contains { $0.isStoredInMemoryOnly }
            || ProcessInfo.processInfo.arguments.contains("-screenshotCleanStore")
    }
}
