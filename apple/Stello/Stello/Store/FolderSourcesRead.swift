import Foundation
import SwiftData
import os

/// Changes made in a folder show up in Stello (grid part 1, Nov 28 2026; web twin:
/// `readFiles` in folders.js). After a folder is read, its Stello files that changed since
/// the last read are read in full:
/// - A file edited outside Stello updates its item, only the fields the file changed
///   (`FolderReader.fileEdits`). The change then syncs like any edit.
/// - A Stello file whose item this Mac doesn't have adds it (`FolderReader.itemFromFile`),
///   with its pictures taken from the folder's media/.
/// - A file Stello wrote itself changes nothing. Only an item's main copy is read: a copy
///   in a later folder merges into it first (`mergeCopies`).
/// - On a folder's first read only new items are taken, never edits.
extension FolderSources {
    nonisolated struct ChangedRead: Sendable {
        var path: String
        var text: String
        var modified: Double
        var size: Int
        /// Picture bytes read with the file, off the main thread (its `images` → `file`).
        var media: [String: Data] = [:]
    }

    func readChanged(_ id: UUID) {
        guard modelContainer != nil, let root = roots[id], let list = unread[id], !list.isEmpty else { return }
        if reading.contains(id) { folderLog.notice("files still being opened; will read again after"); readAgain.insert(id); return }
        // Only files that can change something are opened: edits to take, or items this
        // device doesn't have yet. On a folder's first read that skips almost every file.
        let have = haveIDs()
        var skip: [String] = []
        let paths = list.compactMap { path, takeEdits -> String? in
            guard let entry = indexes[id]?[path] else { skip.append(path); return nil }
            if !takeEdits, have.contains(entry.id.lowercased()), picturesOnly[id]?.contains(path) != true { skip.append(path); return nil }
            return path
        }
        if !skip.isEmpty {
            var left = list
            for p in skip { left[p] = nil }
            unread[id] = left
            Self.saveUnread(id, left)
        }
        folderLog.notice("files to open: \(paths.count), skipped: \(skip.count)")
        guard !paths.isEmpty else { return }
        // A big outside change (thousands of files re-dated or moved at once) is taken a
        // batch at a time, saved after each, with the main thread let go in between, so the
        // app never freezes and a quit keeps what was read (Dec 3 2026: 8,179 files froze it).
        let batch = Array(paths.prefix(Self.readBatchSize))
        let more = paths.count > batch.count
        reading.insert(id)
        // Files opened for their pictures: the picture bytes are read here too, not on the
        // main thread (Dec 6 2026: read there, an iPad filled ~90 items in 4 minutes).
        let forPictures = picturesOnly[id] ?? []
        Task.detached(priority: .utility) {
            let scoped = root.startAccessingSecurityScopedResource()
            defer { if scoped { root.stopAccessingSecurityScopedResource() } }
            var reads: [ChangedRead] = []
            for path in batch {
                guard let r = FolderFiles.read(root.appendingPathComponent(path)) else { continue }
                var read = ChangedRead(path: path, text: r.text, modified: r.modified, size: r.size)
                if forPictures.contains(path) { read.media = Self.pictureBytes(read, root: root) }
                reads.append(read)
            }
            let done = reads
            await MainActor.run { self.finishChanged(id, root: root, done, asked: batch, more: more) }
        }
    }

    /// The bytes of the pictures a file lists, keyed by its `file` value. A picture iCloud
    /// hasn't brought to this device yet is asked for and left out (read next time).
    nonisolated static func pictureBytes(_ read: ChangedRead, root: URL) -> [String: Data] {
        guard let copy = FolderWriter.readCopy(read.text) else { return [:] }
        let dir = root.appendingPathComponent((read.path as NSString).deletingLastPathComponent)
        var out: [String: Data] = [:]
        for entry in copy.header["images"]?.array ?? [] {
            guard let file = entry["file"]?.string else { continue }
            let url = dir.appendingPathComponent(file).standardizedFileURL
            if let data = try? Data(contentsOf: url), !data.isEmpty { out[file] = data; continue }
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
        return out
    }

    /// Changed files read and taken per pass (`readChanged`).
    nonisolated static let readBatchSize = 100

    private func finishChanged(_ id: UUID, root: URL, _ reads: [ChangedRead], asked: [String], more: Bool = false) {
        var more = more
        let began = ContinuousClock.now
        var counts = (edited: 0, added: 0, pictured: 0)
        defer {
            Self.noteBatch(files: reads.count, counts, took: ContinuousClock.now - began, left: unread[id]?.count ?? 0)
            reading.remove(id)
            let again = readAgain.remove(id) != nil
            if again || more {
                // Let the main thread draw and take input before the next batch.
                Task { @MainActor in
                    await Task.yield()
                    self.readChanged(id)
                }
            }
        }
        guard let container = modelContainer else { return }
        let db = ModelContext(container)
        let (entities, paths) = context(id)
        let files = indexes[id] ?? [:]
        var list = unread[id] ?? [:]
        var log = written
        var edited = 0, added = 0, pictured = 0
        var repair: [UUID] = []
        // One fetch for the batch instead of one per file.
        let batchIDs = reads.compactMap { files[$0.path].flatMap { UUID(uuidString: $0.id) } }
        var have: [UUID: Item] = [:]
        if !batchIDs.isEmpty, let found = try? db.fetch(FetchDescriptor<Item>(predicate: #Predicate { batchIDs.contains($0.id) })) {
            for item in found { have[item.id] = item }
        }
        for read in reads {
            let takeEdits = list[read.path] == true
            guard let entry = files[read.path], FolderWriter.isLibraryID(entry.id),
                  let itemID = UUID(uuidString: entry.id) else {
                folderLog.notice("not an item: \(read.path, privacy: .public)"); continue
            }
            let fromCopy = takeFromCopy.remove("\(id.uuidString)|\(read.path)") != nil
            guard fromCopy || (copies(for: itemID).first.map { $0.folderID == id && relativePath($0, root: root) == read.path } ?? false) else {
                let m = copies(for: itemID).first
                folderLog.notice("not the main copy: \(read.path, privacy: .public); main is \(m.map { self.relativePath($0, root: root) ?? $0.fileURL.path } ?? "none", privacy: .public)")
                continue
            }
            let key = itemID.uuidString.lowercased()
            if let item = have[itemID] {
                // Pictures first, whatever else the file holds (Dec 6 2026).
                switch takePictures(item, from: read, root: root) {
                case .filled: pictured += 1
                case .fileMissesThem: if isWritable(id) { repair.append(itemID) }
                case .nothing: break
                }
                if picturesOnly[id]?.remove(read.path) != nil, !takeEdits { continue }
                let last = log[key]
                if let last, last.folderID == id, last.path == read.path, last.modified == read.modified, last.size == read.size {
                    folderLog.notice("Stello's own write: \(read.path, privacy: .public)"); continue
                }
                guard takeEdits else { folderLog.notice("first read, edits not taken: \(read.path, privacy: .public)"); continue }
                let (wire, _) = Self.wire(item)
                if let fields = FolderReader.fileEdits(wire, text: read.text, path: read.path, entities: entities, paths: paths) {
                    var values = (FolderReader.plain(.object(fields)) as? [String: Any]) ?? [:]
                    values["id"] = key
                    guard let row = SyncWire.Row(values) else { continue }
                    SyncWire.apply(row, to: item, skipping: [])
                    if fields["images"] != nil { _ = SyncWire.applyImages(row, to: item) }
                    edited += 1
                    folderLog.notice("read edit \(read.path, privacy: .public): \(fields.keys.joined(separator: ","), privacy: .public)")
                } else {
                    folderLog.notice("no change found: \(read.path, privacy: .public)")
                }
                // What the file holds is what Stello has now: don't write it back.
                log[key] = Written(folderID: id, path: read.path, modified: read.modified, size: read.size, extra: nil)
            } else if let made = FolderReader.itemFromFile(read.text, path: read.path, entities: entities, modified: read.modified) {
                var values = (FolderReader.plain(.object(made.fields)) as? [String: Any]) ?? [:]
                values["id"] = made.id
                guard let row = SyncWire.Row(values) else { continue }
                let (newItem, images) = SyncWire.makeItem(from: row, in: db, queueClassify: true)
                addPictures(images, of: read, root: root)
                have[itemID] = newItem
                log[key] = Written(folderID: id, path: read.path, modified: read.modified, size: read.size, extra: nil)
                added += 1
                folderLog.notice("read new item \(read.path, privacy: .public)")
            }
        }
        for path in asked { list[path] = nil; picturesOnly[id]?.remove(path) }
        written = log
        if picturesOnly[id]?.isEmpty == true, !more {
            picturesOnly[id] = nil
            UserDefaults.standard.set(true, forKey: "stello.folderPictures.filled.\(id.uuidString)")
            folderLog.notice("pictures look-up done")
        }
        if pictured > 0 { folderLog.notice("pictures taken from the folder: \(pictured, privacy: .public)") }
        if !repair.isEmpty {
            // Files that lost their picture links: this device has the pictures, so write them again.
            folderLog.notice("files missing their pictures, written again: \(repair.count, privacy: .public)")
            owe(repair)
            FolderWriteObserver.shared.poke()
        }
        if edited + added + pictured > 0 {
            do { try db.save() } catch {
                folderLog.error("could not save folder changes: \(error.localizedDescription, privacy: .public)")
                more = false // no retry loop: the files stay to read on the next folder read
                return // the files stay to read next time
            }
            if added > 0 { NotificationCenter.default.post(name: SyncBridge.webSavesQueued, object: nil) }
        }
        unread[id] = list
        Self.saveUnread(id, list)
        counts = (edited, added, pictured)
        if added > 0 { haveStale = true; refreshPlain() }   // files read in: their plain cards become items
    }

    enum PictureTake { case filled, fileMissesThem, nothing }

    /// An item this device holds without its pictures takes them from its file and the
    /// folder's media/ (Dec 6 2026: an iPad whose library came over iCloud showed grey
    /// cards; server sync used to bring the bytes). A file that lists no pictures while
    /// this device has some is reported, so it can be written again.
    func takePictures(_ item: Item, from read: ChangedRead, root: URL) -> PictureTake {
        guard let copy = FolderWriter.readCopy(read.text) else { return .nothing }
        let listed = copy.header["images"]?.array ?? []
        let mine = item.images ?? []
        if listed.isEmpty { return mine.isEmpty ? .nothing : .fileMissesThem }
        if mine.isEmpty {
            let list = (FolderReader.plain(FolderReader.images(.array(listed))) as? [[String: Any]]) ?? []
            guard !list.isEmpty, let row = SyncWire.Row(["id": item.id.uuidString.lowercased(), "images": list]) else { return .nothing }
            let added = SyncWire.applyImages(row, to: item)
            addPictures(added, of: read, root: root)
            return added.isEmpty ? .nothing : .filled
        }
        // Picture rows without their bytes: the bytes from media/.
        let empty = mine.compactMap { image -> (ItemImage, String)? in
            guard let path = SyncWire.webPath(of: image), image.data == nil else { return nil }
            return (image, path)
        }
        guard !empty.isEmpty else { return .nothing }
        addPictures(empty, of: read, root: root)
        return empty.contains { $0.0.data != nil } ? .filled : .nothing
    }

    /// Once per folder on this device: open the files of items that have no pictures here,
    /// for their pictures only (no edits taken). Read in the usual batches of 100.
    func findMissingPicturesOnce(_ id: UUID) {
        let key = "stello.folderPictures.filled.\(id.uuidString)"
        guard !UserDefaults.standard.bool(forKey: key), picturesOnly[id] == nil, let container = modelContainer,
              let files = indexes[id], !files.isEmpty else { return }
        picturesOnly[id] = []
        Task.detached(priority: .utility) {
            let missing = Self.itemsWithoutPictures(container)
            await MainActor.run {
                var paths = Set<String>()
                for (path, entry) in files where missing.contains(entry.id.lowercased()) { paths.insert(path) }
                folderLog.notice("items without pictures to look up: \(paths.count, privacy: .public)")
                // Marked done only once every file is read, so a quit midway picks it up again.
                guard !paths.isEmpty else { UserDefaults.standard.set(true, forKey: key); return }
                self.picturesOnly[id, default: []].formUnion(paths)
                var list = self.unread[id] ?? [:]
                for p in paths where list[p] == nil { list[p] = false }
                self.unread[id] = list
                Self.saveUnread(id, list)
                self.readChanged(id)
            }
        }
    }

    /// Ids (lowercased) of items with no picture rows, or a picture row without bytes.
    nonisolated static func itemsWithoutPictures(_ container: ModelContainer) -> Set<String> {
        let db = ModelContext(container)
        var all = FetchDescriptor<Item>()
        all.propertiesToFetch = [\.id]
        let ids = Set(((try? db.fetch(all)) ?? []).map(\.id))
        var withRows = Set<UUID>(), empty = Set<UUID>()
        for image in (try? db.fetch(FetchDescriptor<ItemImage>(predicate: #Predicate { $0.data != nil }))) ?? [] {
            if let i = image.item?.id { withRows.insert(i) }
        }
        for image in (try? db.fetch(FetchDescriptor<ItemImage>(predicate: #Predicate { $0.data == nil }))) ?? [] {
            if let i = image.item?.id { empty.insert(i) }
        }
        return Set(ids.subtracting(withRows).union(empty).map { $0.uuidString.lowercased() })
    }

    /// The last batch, in Application Support/folder-read-last.txt, so a read's speed can be
    /// checked on a device (like dedupe-last.txt).
    static func noteBatch(files: Int, _ c: (edited: Int, added: Int, pictured: Int), took: Duration, left: Int) {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let ms = Int(took.components.seconds * 1_000 + took.components.attoseconds / 1_000_000_000_000_000)
        let line = "\(ISO8601DateFormatter().string(from: .now)) files=\(files) edited=\(c.edited) added=\(c.added) pictures=\(c.pictured) main_ms=\(ms) left=\(left)\n"
        let url = dir.appendingPathComponent("folder-read-last.txt")
        if let h = try? FileHandle(forWritingTo: url), (try? h.seekToEnd()) ?? 0 < 200_000 {
            h.write(Data(line.utf8)); try? h.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    /// Ids (lowercased) of every item this device holds.
    func haveIDs() -> Set<String> {
        guard let container = modelContainer else { return [] }
        return Self.libraryIDs(container)
    }

    /// The ids (lowercased) of every item the library holds. Safe off the main thread.
    nonisolated static func libraryIDs(_ container: ModelContainer) -> Set<String> {
        var d = FetchDescriptor<Item>()
        d.propertiesToFetch = [\.id]
        return Set(((try? ModelContext(container).fetch(d)) ?? []).map { $0.id.uuidString.lowercased() })
    }

    /// Pictures of an item new to this Mac: the bytes already copied into the folder's media/.
    private func addPictures(_ images: [(ItemImage, String)], of read: ChangedRead, root: URL) {
        guard !images.isEmpty, let copy = FolderWriter.readCopy(read.text) else { return }
        let scoped = root.startAccessingSecurityScopedResource()
        defer { if scoped { root.stopAccessingSecurityScopedResource() } }
        let dir = (read.path as NSString).deletingLastPathComponent
        for (image, path) in images {
            guard let entry = (copy.header["images"]?.array ?? []).first(where: { $0["path"]?.string == path }),
                  let file = entry["file"]?.string else { continue }
            if let data = read.media[file] { image.data = data; continue }
            let url = root.appendingPathComponent(dir).appendingPathComponent(file).standardizedFileURL
            if let data = try? Data(contentsOf: url), !data.isEmpty { image.data = data }
        }
    }

    /// Writes items this Mac holds that no folder has into the new-saves folder (the check
    /// in Settings › Folders). Returns how many were written.
    @discardableResult
    func putBack(_ items: [Item]) -> Int {
        var wrote = 0
        for item in items where !holds(item.id) { if write(item) != nil { wrote += 1 } }
        return wrote
    }
}
