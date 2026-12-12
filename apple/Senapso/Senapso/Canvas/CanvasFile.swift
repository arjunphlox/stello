import Foundation

/// Canvases and saved views as files in the Senapso folder (folder-only plan, step 6).
/// Web twin: src/lib/folder-canvas.js; shared cases in test/fixtures/folder-canvas.json.
///
/// Each canvas is one JSON Canvas file, `projects/<name>.canvas` (jsoncanvas.org, the open
/// format Obsidian reads): cards are `file` nodes pointing at the item files, notes are
/// `text` nodes, groups are `group` nodes, links are edges. The full canvas doc rides along
/// under `senapso` with the canvas id and a save counter:
/// `{ nodes, edges, senapso: { id, name, rev, updated_at, doc } }`.
/// The id, not the file name, says which canvas a file is. A card moved in another tool (its
/// node's x/y) wins over the spot in `senapso.doc`. A plain JSON Canvas with no `senapso` block
/// still opens: its file nodes that point at item files become the cards.
nonisolated enum CanvasFile {
    static let dir = "projects"
    static let ext = ".canvas"

    /// One canvas as read from (or written to) its file.
    struct Project: Sendable, Equatable {
        var id: String
        var name: String
        var rev: Int
        var updatedAt: String?
        var doc: CanvasDoc
    }

    // MARK: - Names

    /// A canvas name as a file name (folder-canvas.js `cleanName`): characters no file system
    /// allows become spaces, runs of spaces become one, no leading or trailing dots or spaces,
    /// at most 100 characters.
    static func cleanName(_ name: String) -> String {
        let bad: Set<Character> = ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]
        var out = ""
        var space = false
        for ch in name.precomposedStringWithCanonicalMapping {
            let control = ch.unicodeScalars.allSatisfy { $0.value < 0x20 || $0.value == 0x7F }
            if bad.contains(ch) || control || ch.isWhitespace {
                if !space { out.append(" "); space = true }
            } else {
                out.append(ch); space = false
            }
        }
        func trim(_ s: String) -> String {
            var s = Substring(s)
            while let f = s.first, f == " " || f == "." { s.removeFirst() }
            while let l = s.last, l == " " || l == "." { s.removeLast() }
            return String(s)
        }
        return trim(String(trim(out).prefix(100)))
    }

    /// `<name>.canvas`; another canvas already using that name (`taken`: lower-cased file
    /// names of other canvases) adds the id.
    static func fileName(_ name: String, id: String, taken: Set<String> = []) -> String {
        var base = cleanName(name)
        if base.isEmpty { base = id == "library" ? "Library canvas" : "Untitled canvas" }
        let plain = base + ext
        if !taken.contains(plain.lowercased()) { return plain }
        return "\(base)-\(FolderWriter.safeName(id, fallback: "canvas"))\(ext)"
    }

    /// An id for a canvas file that has none (a JSON Canvas made in another tool).
    static func idFromFileName(_ file: String) -> String {
        let stem = Self.stem(file)
        return String(("file-" + FolderWriter.safeName(stem, fallback: "canvas")).prefix(64))
    }

    static func stem(_ file: String) -> String {
        let last = (file as NSString).lastPathComponent
        return last.lowercased().hasSuffix(ext) ? String(last.dropLast(ext.count)) : last
    }

    static func cardNodeID(_ slug: String) -> String { "card-\(FolderWriter.safeName(slug))" }

    private static func idOK(_ s: String) -> Bool {
        !s.isEmpty && s.count <= 64 && s.unicodeScalars.allSatisfy {
            ($0.value >= 0x30 && $0.value <= 0x39) || ($0.value >= 0x41 && $0.value <= 0x5A) ||
            ($0.value >= 0x61 && $0.value <= 0x7A) || $0 == "_" || $0 == "-"
        }
    }

    // MARK: - Write

    /// The file's bytes. `pathFor(slug)` → the item's file path from the folder root, or nil.
    static func data(_ p: Project, pathFor: (String) -> String?) -> Data? {
        var doc = p.doc
        doc.name = p.name
        doc.v = doc.v ?? CanvasDoc.version
        let w = 240.0, h = 300.0
        var nodes: [[String: Any]] = []
        var edges: [[String: Any]] = []
        var pos: [String: (x: Double, y: Double, id: String)] = [:]
        for c in doc.cards {
            let id = cardNodeID(c.slug)
            let x = c.x.rounded(), y = c.y.rounded()
            pos[c.slug] = (x, y, id)
            if let file = pathFor(c.slug) {
                nodes.append(["id": id, "type": "file", "file": file, "x": x, "y": y, "width": w, "height": h])
            } else {
                nodes.append(["id": id, "type": "text", "text": c.slug, "x": x, "y": y, "width": w, "height": 80.0])
            }
        }
        for n in doc.notes {
            guard let x = n.x, let y = n.y, !n.text.isEmpty else { continue }
            nodes.append(["id": "note-\(n.id)", "type": "text", "text": n.text, "x": x.rounded(), "y": y.rounded(), "width": w, "height": 120.0])
        }
        var groupNodes: [[String: Any]] = []
        for g in doc.groups {
            let m = g.slugs.compactMap { pos[$0] }
            guard !m.isEmpty else { continue }
            let x0 = m.map(\.x).min()! - 40, y0 = m.map(\.y).min()! - 60
            let x1 = m.map { $0.x + w }.max()! + 40, y1 = m.map { $0.y + h }.max()! + 40
            groupNodes.append(["id": "group-\(g.id)", "type": "group", "label": g.name, "x": x0, "y": y0, "width": x1 - x0, "height": y1 - y0])
        }
        nodes = groupNodes.reversed() + nodes
        for l in doc.links {
            guard let a = pos[l.a], let b = pos[l.b] else { continue }
            edges.append(["id": "link-\(l.id)", "fromNode": a.id, "toNode": b.id, "label": l.label ?? l.kind])
        }
        guard let docData = try? JSONEncoder().encode(doc),
              let docJSON = try? JSONSerialization.jsonObject(with: docData) else { return nil }
        let senapso: [String: Any] = [
            "id": p.id, "name": p.name, "rev": max(1, p.rev),
            "updated_at": p.updatedAt ?? Self.now(),
            "doc": docJSON,
        ]
        let root: [String: Any] = ["nodes": nodes, "edges": edges, "senapso": senapso]
        guard var out = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return nil }
        out.append(0x0A)
        return out
    }

    // MARK: - Read

    /// The canvas in a file, or nil when it isn't a JSON Canvas. `file` = its path (for the id
    /// and name when the file has no `senapso` block); `slugForPath(path)` → the item slug a
    /// file node points at, or nil.
    static func read(_ data: Data, file: String, slugForPath: (String) -> String?) -> Project? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let nodes = (json["nodes"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
        let stem = Self.stem(file)
        if let st = json["senapso"] as? [String: Any] {
            var doc = CanvasDoc(name: stem)
            if let raw = st["doc"], JSONSerialization.isValidJSONObject(raw),
               let d = try? JSONSerialization.data(withJSONObject: raw),
               let decoded = try? JSONDecoder().decode(CanvasDoc.self, from: d) {
                doc = decoded
            }
            let name = (st["name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? ((json["senapso"] as? [String: Any])?["doc"] as? [String: Any])?["name"] as? String ?? stem
            doc.name = name
            // Positions changed in another tool win.
            var byID: [String: [String: Any]] = [:]
            for n in nodes where (n["type"] as? String) == "file" || (n["type"] as? String) == "text" {
                if let id = n["id"] as? String { byID[id] = n }
            }
            for i in doc.cards.indices {
                if let n = byID[cardNodeID(doc.cards[i].slug)], let x = number(n["x"]), let y = number(n["y"]) {
                    doc.cards[i].x = x.rounded(); doc.cards[i].y = y.rounded()
                }
            }
            let id = (st["id"] as? String).flatMap { idOK($0) ? $0 : nil } ?? idFromFileName(file)
            let rev = (st["rev"] as? Int).flatMap { $0 > 0 ? $0 : nil } ?? 1
            return Project(id: id, name: name, rev: rev, updatedAt: st["updated_at"] as? String, doc: doc)
        }
        guard json["nodes"] is [Any] else { return nil }
        var doc = CanvasDoc(name: stem)
        doc.v = CanvasDoc.version
        var seen = Set<String>()
        for n in nodes where (n["type"] as? String) == "file" {
            guard let path = n["file"] as? String, let slug = slugForPath(path), seen.insert(slug).inserted else { continue }
            doc.cards.append(.init(slug: slug, x: (number(n["x"]) ?? 0).rounded(), y: (number(n["y"]) ?? 0).rounded()))
        }
        return Project(id: idFromFileName(file), name: stem, rev: 1, updatedAt: nil, doc: doc)
    }

    /// The copy to keep when two files hold the same canvas: the higher rev, then the later save.
    static func newer(_ a: Project?, _ b: Project?) -> Project? {
        guard let a else { return b }
        guard let b else { return a }
        if a.rev != b.rev { return a.rev > b.rev ? a : b }
        return (a.updatedAt ?? "") >= (b.updatedAt ?? "") ? a : b
    }

    /// 2026-12-03T10:00:00.000Z, as the web writes `updated_at`.
    static func now() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: .now)
    }

    private static func number(_ v: Any?) -> Double? {
        if let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.doubleValue }
        return nil
    }
}
