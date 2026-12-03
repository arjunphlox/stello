import Foundation
import SwiftData
import os

/// Folder-only plan, step 6 groundwork (Dec 3 2026): before the old copies (Cloudflare,
/// iCloud sync) retire, everything they hold that the folder doesn't goes into the folder.
/// Runs once, on the Mac only (it holds the whole library and the web account), after the
/// folders are fully read. Nothing on Cloudflare or iCloud is deleted.
///
/// 1. Canvases and saved views: each one on the web account, and each one only this Mac
///    has, that no folder holds a file for is written to projects/<name>.canvas, keeping
///    the web's rev so every app sees the same copy.
/// 2. Items: each item this Mac holds that no folder has a file for is written to the
///    new-saves folder (Arjun's pick, Dec 2: no review list). Items whose file sits in a
///    folder's .trash/ were deleted there and are left out, so nothing deleted comes back.
///
/// Each part is marked done only when it fully worked, so a failed run tries again on the
/// next launch.
@MainActor
enum FolderMoveIn {
    private static let log = Logger(subsystem: "com.arjunphlox.Stello", category: "move-in")
    /// v2 (Dec 3 2026): v1 skipped canvases the Nov 27 export had already written, even when
    /// the web copy had changed since; v2 brings those up to date too.
    static let canvasesKey = "stello.moveIn.canvases.v2"
    static let itemsKey = "stello.moveIn.items.v1"
    private static var running = false

    static func runOnce(container: ModelContainer) async {
        #if os(macOS)
        guard !running, !ProcessInfo.processInfo.arguments.contains("-screenshotCleanStore") else { return }
        let d = UserDefaults.standard
        guard !d.bool(forKey: canvasesKey) || !d.bool(forKey: itemsKey) else { return }
        running = true
        defer { running = false }
        // Wait (up to 15 min) until every folder is read and iCloud has every file here:
        // a file not downloaded yet would look like a missing item.
        let sources = FolderSources.shared
        for _ in 0..<180 {
            if ready(sources) { break }
            try? await Task.sleep(for: .seconds(5))
        }
        guard ready(sources) else { log.notice("folders not ready; trying next launch"); return }
        if !d.bool(forKey: canvasesKey), await moveCanvases() { d.set(true, forKey: canvasesKey) }
        if !d.bool(forKey: itemsKey), await moveItems(container: container) { d.set(true, forKey: itemsKey) }
        #endif
    }

    private static func ready(_ s: FolderSources) -> Bool {
        guard !s.folders.isEmpty, s.canWriteCanvases, !s.held.isEmpty else { return false }
        if s.status.values.contains(.reading) || !s.downloading.isEmpty { return false }
        return !s.broken.values.contains { $0.values.contains { $0.reason == "not-downloaded" } }
    }

    // MARK: - Canvases

    /// Returns true when every canvas is in the folder.
    private static func moveCanvases() async -> Bool {
        let store = CanvasStore.shared
        let sources = FolderSources.shared
        let onDisk = store.readDisk()
        var wrote = 0, failed = 0
        var server: Set<String> = []
        if let api = CanvasAPI.current {
            guard let list = try? await api.list() else { log.notice("canvases: web list failed; trying next launch"); return false }
            for s in list {
                server.insert(s.id)
                // A file no app has saved yet (the Nov 27 export wrote it, so it has no
                // updated_at) is replaced when the web copy has moved on since. A file an app
                // has saved is newer than the web copy and stays.
                let there = onDisk[s.id]
                if let there, there.project.updatedAt != nil || s.rev <= there.project.rev { continue }
                guard let project = try? await api.get(s.id) else { failed += 1; continue }
                var doc = project.doc ?? CanvasDoc()
                if s.id == CanvasStore.libraryID && doc.cards.isEmpty && doc.notes.isEmpty && doc.links.isEmpty { continue }
                doc.name = project.name ?? doc.name
                if write(id: s.id, doc: doc, rev: max(1, project.rev), sources: sources, onDisk: onDisk, over: there?.ref) { wrote += 1 } else { failed += 1 }
            }
        }
        // Canvases only this Mac has (made offline or signed out).
        for (id, doc) in CanvasStore.storedDocs() where !server.contains(id) && onDisk[id] == nil {
            guard !id.hasPrefix("local-screenshot"), !(doc.cards.isEmpty && doc.notes.isEmpty && doc.links.isEmpty) else { continue }
            if write(id: id, doc: doc, rev: 1, sources: sources, onDisk: onDisk) { wrote += 1 } else { failed += 1 }
        }
        log.notice("canvases moved or brought up to date in the folder: \(wrote, privacy: .public), failed: \(failed, privacy: .public)")
        store.readDisk()
        await store.refreshList()
        await store.pull()
        return failed == 0
    }

    private static func write(id: String, doc: CanvasDoc, rev: Int, sources: FolderSources,
                              onDisk: [String: (ref: FolderSources.CanvasFileRef, project: CanvasFile.Project)],
                              over: FolderSources.CanvasFileRef? = nil) -> Bool {
        var d = doc
        d.v = d.v ?? CanvasDoc.version
        let taken = Set(onDisk.map { ($0.value.ref.file as NSString).lastPathComponent.lowercased() })
            .union(sources.canvasFiles().map { ($0.ref.file as NSString).lastPathComponent.lowercased() })
        let name = d.name.isEmpty ? (id == CanvasStore.libraryID ? "Library canvas" : "Untitled canvas") : d.name
        // Bringing an existing file up to date keeps its name and folder.
        let file = over?.file ?? "\(CanvasFile.dir)/\(CanvasFile.fileName(name, id: id, taken: taken))"
        let project = CanvasFile.Project(id: id, name: name, rev: rev, updatedAt: CanvasFile.now(), doc: d)
        let paths = sources.itemPaths(slugs: d.cards.map(\.slug))
        guard let data = CanvasFile.data(project, pathFor: { paths[$0] }) else { return false }
        return sources.writeCanvas(data, file: file, in: over?.folderID, replacing: nil) != nil
    }

    // MARK: - Items

    /// Returns true when every item without a file got one.
    private static func moveItems(container: ModelContainer) async -> Bool {
        let sources = FolderSources.shared
        let held = sources.held
        let all = (try? ModelContext(container).fetch(FetchDescriptor<Item>())) ?? []
        let missing = all.filter { !held.contains($0.id.uuidString.lowercased()) }
        guard !missing.isEmpty else { log.notice("items: every item has a file"); return true }
        let trashed = await trashedIDs(sources)
        let toWrite = missing.filter { !trashed.contains($0.id.uuidString.lowercased()) }
        log.notice("items without a file: \(missing.count, privacy: .public), deleted in a folder: \(missing.count - toWrite.count, privacy: .public), to write: \(toWrite.count, privacy: .public)")
        var wrote = 0
        for (i, item) in toWrite.enumerated() {
            if !sources.holds(item.id), sources.write(item) != nil { wrote += 1 }
            if i % 50 == 49 { await Task.yield() }
        }
        log.notice("items written into the folder: \(wrote, privacy: .public) of \(toWrite.count, privacy: .public)")
        return wrote == toWrite.count
    }

    /// Ids of the item files in every folder's .trash/ (read off the main thread).
    private static func trashedIDs(_ sources: FolderSources) async -> Set<String> {
        let roots = sources.folders.compactMap { sources.roots[$0.id] }
        return await Task.detached(priority: .utility) {
            var ids = Set<String>()
            let fm = FileManager.default
            for root in roots {
                let trash = root.appendingPathComponent(FolderWriter.trashDir, isDirectory: true)
                guard let walk = fm.enumerator(at: trash, includingPropertiesForKeys: nil) else { continue }
                for case let url as URL in walk where url.pathExtension.lowercased() == "md" {
                    guard let h = try? FileHandle(forReadingFrom: url) else { continue }
                    let head = (try? h.read(upToCount: 4096)) ?? Data()
                    try? h.close()
                    if let id = FolderScanner.headerID(String(decoding: head, as: UTF8.self)) { ids.insert(id.lowercased()) }
                }
            }
            return ids
        }.value
    }
}
