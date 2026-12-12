import Foundation
import SwiftData
import os

/// Canvases and saved views live in each folder's projects/ as JSON Canvas files
/// (`CanvasFile`; web twin: the canvas helpers in folders.js). CanvasStore reads and
/// writes them through these. Files are small and few, so they're read whole.
extension FolderSources {
    struct CanvasFileRef: Codable, Sendable, Equatable {
        var folderID: UUID
        var file: String
    }

    /// Can canvases be written (a reachable folder that takes new saves)?
    var canWriteCanvases: Bool { canvasHome != nil }

    /// The folder new canvases go into: the new-saves folder, else the first writable one.
    private var canvasHome: UUID? {
        if let id = savesFolderID, isWritable(id) { return id }
        return folders.first(where: { isWritable($0.id) })?.id
    }

    /// Every canvas file in the reachable folders. Files iCloud hasn't downloaded yet are
    /// asked for and read next time.
    func canvasFiles() -> [(ref: CanvasFileRef, data: Data)] {
        var out: [(CanvasFileRef, Data)] = []
        let fm = FileManager.default
        for f in folders {
            guard let root = roots[f.id] else { continue }
            let dir = root.appendingPathComponent(CanvasFile.dir, isDirectory: true)
            guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { continue }
            for name in names {
                // A file not downloaded yet shows as ".<name>.icloud".
                if name.hasPrefix("."), name.hasSuffix(".icloud") {
                    let real = String(name.dropFirst().dropLast(".icloud".count))
                    if real.lowercased().hasSuffix(CanvasFile.ext) {
                        try? fm.startDownloadingUbiquitousItem(at: dir.appendingPathComponent(real))
                    }
                    continue
                }
                guard !name.hasPrefix("."), name.lowercased().hasSuffix(CanvasFile.ext),
                      let data = try? Data(contentsOf: dir.appendingPathComponent(name)) else { continue }
                out.append((CanvasFileRef(folderID: f.id, file: "\(CanvasFile.dir)/\(name)"), data))
            }
        }
        return out
    }

    func readCanvas(_ ref: CanvasFileRef) -> Data? {
        guard let root = roots[ref.folderID] else { return nil }
        return try? Data(contentsOf: root.appendingPathComponent(ref.file))
    }

    /// Writes a canvas file into `folderID` (else the new-saves folder). A renamed canvas
    /// passes its old file, which moves to .trash/. Returns where it was written, or nil.
    func writeCanvas(_ data: Data, file: String, in folderID: UUID?, replacing old: String?) -> CanvasFileRef? {
        guard let id = folderID.flatMap({ isWritable($0) ? $0 : nil }) ?? canvasHome, let root = roots[id] else { return nil }
        do {
            try FolderFiles.write(data, to: root.appendingPathComponent(file))
            if let old, old != file, id == folderID {
                try? FolderFiles.move(root.appendingPathComponent(old), to: root.appendingPathComponent(FolderWriter.trashPath(old)))
            }
            folderLog.info("wrote canvas \(file, privacy: .public)")
            return CanvasFileRef(folderID: id, file: file)
        } catch {
            folderLog.error("canvas write failed \(file, privacy: .public): \(String(describing: error), privacy: .public)")
            lastWriteError = Self.plainWords(error)
            return nil
        }
    }

    /// Deleting a canvas moves its file to that folder's .trash/<day>/.
    func trashCanvas(_ ref: CanvasFileRef) {
        guard isWritable(ref.folderID), let root = roots[ref.folderID] else { return }
        do {
            try FolderFiles.move(root.appendingPathComponent(ref.file), to: root.appendingPathComponent(FolderWriter.trashPath(ref.file)))
        } catch {
            folderLog.error("canvas to .trash failed \(ref.file, privacy: .public): \(String(describing: error), privacy: .public)")
        }
    }

    /// Folder-root path of an item's main Senapso file (for JSON Canvas file nodes), or nil.
    func itemPath(_ itemID: UUID) -> String? {
        guard let loc = copies(for: itemID).first, let root = roots[loc.folderID] else { return nil }
        return relativePath(loc, root: root)
    }

    /// Folder-root paths of the items with these slugs (for JSON Canvas file nodes).
    func itemPaths(slugs: [String]) -> [String: String] {
        guard let container = modelContainer, !slugs.isEmpty else { return [:] }
        let want = Array(Set(slugs))
        let found = (try? ModelContext(container).fetch(FetchDescriptor<Item>(predicate: #Predicate { want.contains($0.slug) }))) ?? []
        var out: [String: String] = [:]
        for item in found where out[item.slug] == nil { if let p = itemPath(item.id) { out[item.slug] = p } }
        return out
    }
}
