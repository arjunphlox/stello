import Foundation
import CoreGraphics
import Observation

/// The open canvas: a local copy on this device plus its file in the Senapso folder,
/// `projects/<name>.canvas` (`CanvasFile`), the same file the web canvas edits. Saves are
/// whole-doc, 1.2 s after the last change (as on the web); each adds one to the file's
/// rev, and a file saved meanwhile by another device (a higher rev) is adopted instead of
/// overwritten. With no folder to write to, the local copy keeps working and is written
/// on the next change once a folder is there.
@Observable
@MainActor
final class CanvasStore {
    static let shared = CanvasStore()

    private(set) var currentID: String
    private(set) var doc = CanvasDoc()
    private(set) var rev = 0
    /// Set when another device's copy replaced ours; the view shows it once.
    var notice: String?
    /// What Constellation shows on the calendar's stage (TimeGridConstellation.swift).
    var con: ConstellationCanvas?

    /// Free (`canvas`) or laid out by the app (`grid`: Time or Kind). Kept in step with
    /// `arrange`; "Show on Canvas" and Add to canvas set it to `.canvas`.
    var viewMode: CanvasViewMode {
        didSet {
            if viewMode == .canvas, arrange != .free { arrange = .free }
            if viewMode == .grid, arrange == .free { arrange = .time }
            // Screenshot runs share the real app's settings; they must not change them.
            guard !currentID.hasPrefix("local-screenshot") else { return }
            UserDefaults.standard.set(viewMode.rawValue, forKey: Self.viewKey)
        }
    }
    /// One canvas, many views (Dec 1 2026, web `senapso.canvas.show`): "all", or the id of
    /// a saved view (one of the canvases), which shows only its saves.
    var show: String = "all" {
        didSet { if !isShot, show != oldValue { UserDefaults.standard.set(show, forKey: Self.showKey) } }
    }
    /// Time, Kind or Free (web `senapso.canvas.arrange`). Free needs a saved view.
    var arrange: CanvasArrange = .time {
        didSet {
            guard arrange != oldValue else { return }
            if arrange == .free, show == Self.allID { show = currentID }
            let m: CanvasViewMode = arrange == .free ? .canvas : .grid
            if viewMode != m { viewMode = m }
            if !isShot { UserDefaults.standard.set(arrange.rawValue, forKey: Self.arrangeKey) }
        }
    }
    static let allID = "all"
    /// The saves the canvas shows, or nil for all of them.
    var shownSlugs: Set<String>? { show == Self.allID ? nil : slugs }
    /// The shown view's name ("All" for everything).
    var showName: String {
        show == Self.allID ? "All" : (doc.name.isEmpty ? (canvases.first { $0.id == show }?.name ?? "Untitled view") : doc.name)
    }
    /// Canvases for the doc menu: this account's, plus device-only ones.
    private(set) var canvases: [CanvasListEntry] = []
    @ObservationIgnored private var pushTask: Task<Void, Never>?
    @ObservationIgnored private var dirty = false
    @ObservationIgnored private var pushing = false

    private let isShot: Bool

    private static let currentKey = "senapso.canvas.current"
    private static let listKey = "senapso.canvas.list"
    /// Not "senapso.view": an early test run left a stale value under that name in
    /// the real app's settings, so the shipped key starts clean.
    private static let viewKey = "senapso.viewMode"
    private static let showKey = "senapso.canvas.show"
    private static let arrangeKey = "senapso.canvas.arrange"
    static let libraryID = "library"

    private init() {
        // Screenshot / demo runs use a throwaway local canvas: never the real doc,
        // never pushed to the server, and they start in Grid.
        let isShot = ProcessInfo.processInfo.arguments.contains("-screenshotCleanStore")
        self.isShot = isShot
        currentID = isShot ? "local-screenshot"
            : UserDefaults.standard.string(forKey: Self.currentKey) ?? Self.libraryID
        // `-screenshotCalendar` shots also start on the main screen, without saving it.
        let startOnGrid = isShot || ProcessInfo.processInfo.arguments.contains("-screenshotCalendar")
        viewMode = startOnGrid ? .grid
            : UserDefaults.standard.string(forKey: Self.viewKey).flatMap(CanvasViewMode.init(rawValue:))
                .map { $0 == .split ? .canvas : $0 } ?? .grid
        // Show / Arrange: older installs had only the switch (Constellation → Free).
        let savedArrange = isShot ? nil : UserDefaults.standard.string(forKey: Self.arrangeKey).flatMap(CanvasArrange.init(rawValue:))
        // Launch tests (SenapsoUITests) start a clean run in a given view: `-senapso.canvas.show
        // local-test -senapso.canvas.arrange kind`. Launch arguments only, never saved.
        let shotArgs = isShot ? UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain) : [:]
        let shotArrange = (shotArgs[Self.arrangeKey] as? String).flatMap(CanvasArrange.init(rawValue:))
        arrange = startOnGrid ? shotArrange ?? .time : savedArrange ?? (viewMode == .canvas ? .free : .time)
        show = isShot ? shotArgs[Self.showKey] as? String ?? Self.allID : UserDefaults.standard.string(forKey: Self.showKey) ?? (arrange == .free ? currentID : Self.allID)
        if arrange == .free, show == Self.allID { show = currentID }
        if show != Self.allID, show != currentID { currentID = show }
        if arrange == .free, viewMode != .canvas { viewMode = .canvas }
        if currentID == "local-screenshot" { try? FileManager.default.removeItem(at: localURL) }
        loadLocal()
    }

    /// Show everything, or one saved view (opens that canvas; Free stays on it).
    func setShow(_ id: String) async {
        if id == Self.allID {
            if arrange == .free { arrange = .time }
            show = id
            return
        }
        await switchTo(id)
        show = id
    }

    /// A new, empty saved view named `name`, shown in Free so saves can be dropped in.
    func newView(_ name: String) async {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        await newCanvas(copy: false)
        rename(n)
        show = currentID
        arrange = .free
        await refreshList()
    }

    var slugs: Set<String> { Set(doc.cards.map(\.slug)) }

    /// Each view's saves, for the counts in the view menu: the open view from its doc,
    /// the others as the server last listed them, else this device's copy (nil = unknown).
    func slugs(of id: String) -> [String]? {
        if id == currentID { return doc.cards.map(\.slug) }
        if let s = canvases.first(where: { $0.id == id })?.slugs { return s }
        return localSlugs[id]
    }
    @ObservationIgnored private var localSlugs: [String: [String]] = [:]

    // MARK: - Local copy

    private static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appending(path: "Canvas", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private struct Local: Codable { var rev: Int; var doc: CanvasDoc }

    private var localURL: URL { Self.localURL(for: currentID) }

    private static func localURL(for id: String) -> URL {
        let safe = id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return folder.appending(path: "\(safe.isEmpty ? libraryID : safe).json")
    }

    private func loadLocal() {
        if let data = try? Data(contentsOf: localURL),
           let local = try? JSONDecoder().decode(Local.self, from: data) {
            doc = local.doc
            rev = local.rev
        } else {
            doc = CanvasDoc()
            rev = 0
        }
    }

    private func saveLocal() {
        guard let data = try? JSONEncoder().encode(Local(rev: rev, doc: doc)) else { return }
        try? data.write(to: localURL, options: .atomic)
        if !isShot { WidgetCacheWriter.shared.poke() }
    }

    /// Canvas docs kept on this device, by file id (the widgets' pinned canvas reads these).
    static func storedDocs() -> [String: CanvasDoc] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var out: [String: CanvasDoc] = [:]
        for f in files where f.pathExtension == "json" {
            let id = f.deletingPathExtension().lastPathComponent
            guard !id.hasPrefix("local-screenshot"), let data = try? Data(contentsOf: f),
                  let local = try? JSONDecoder().decode(Local.self, from: data) else { continue }
            out[id] = local.doc
        }
        return out
    }

    // MARK: - Folder copy (projects/<name>.canvas)

    /// Where each canvas's file is, by canvas id (kept between launches).
    @ObservationIgnored private var fileRefs: [String: FolderSources.CanvasFileRef] = {
        guard let d = UserDefaults.standard.data(forKey: "senapso.canvas.files") else { return [:] }
        return (try? JSONDecoder().decode([String: FolderSources.CanvasFileRef].self, from: d)) ?? [:]
    }() {
        didSet { if !isShot, let d = try? JSONEncoder().encode(fileRefs) { UserDefaults.standard.set(d, forKey: "senapso.canvas.files") } }
    }
    /// Canvas files as last read, by canvas id.
    @ObservationIgnored private var onDisk: [String: (ref: FolderSources.CanvasFileRef, project: CanvasFile.Project)] = [:]
    @ObservationIgnored private var diskRead = false

    private var canWrite: Bool { !isShot && FolderSources.shared.canWriteCanvases }

    /// Reads every canvas file in the folders (the newest copy wins when two hold one id).
    @discardableResult
    func readDisk() -> [String: (ref: FolderSources.CanvasFileRef, project: CanvasFile.Project)] {
        guard !isShot else { return [:] }
        var next: [String: (ref: FolderSources.CanvasFileRef, project: CanvasFile.Project)] = [:]
        for f in FolderSources.shared.canvasFiles() {
            guard let p = CanvasFile.read(f.data, file: f.ref.file, slugForPath: Self.slugForPath) else { continue }
            if let had = next[p.id], CanvasFile.newer(had.project, p) == had.project { continue }
            next[p.id] = (f.ref, p)
        }
        onDisk = next
        diskRead = true
        var refs = fileRefs
        for (id, e) in next { refs[id] = e.ref }
        if refs != fileRefs { fileRefs = refs }
        return next
    }

    /// Item files are named after their slug.
    nonisolated static func slugForPath(_ path: String) -> String? {
        let last = (path as NSString).lastPathComponent
        guard last.lowercased().hasSuffix(".md") else { return nil }
        let stem = String(last.dropLast(3))
        return stem.isEmpty ? nil : stem
    }

    /// Launch and coming back to Senapso: read the canvas files again (another device may
    /// have changed them through iCloud) and write ours if it's newer.
    func syncWithFolder() async {
        guard !isShot, !dirty, !pushing else { return }
        await refreshList()
        await pull()
    }

    /// Read this canvas's file. Newer and no edits of ours pending: adopt it.
    /// Ours is newer, or there's no file yet: write ours.
    func pull() async {
        guard canWrite else { return }
        readDisk()
        guard let e = onDisk[currentID] else {
            if !doc.cards.isEmpty || !doc.links.isEmpty || !doc.notes.isEmpty || currentID != Self.libraryID { queuePush() }
            return
        }
        let p = e.project
        if p.rev > rev && !dirty {
            adopt(p)
        } else if p.rev == rev, p.doc.v != CanvasDoc.version {
            adopt(p)
        } else if p.rev < rev {
            queuePush()
        }
    }

    private func adopt(_ project: CanvasFile.Project) {
        rev = project.rev
        var next = project.doc
        // Library docs older than v2 were auto-filled with the whole library; the
        // web clears them once (cards, groups, free notes) and writes back.
        if next.v != CanvasDoc.version {
            next.v = CanvasDoc.version
            if currentID == Self.libraryID {
                next.cards = []; next.groups = []; next.notes = []
                queuePush()
            }
        }
        doc = next
        saveLocal()
    }

    private func queuePush() {
        guard canWrite, !currentID.hasPrefix("local-screenshot") else { return }
        dirty = true
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1200))
            guard !Task.isCancelled else { return }
            await self?.push()
        }
    }

    private enum WriteResult { case saved(Int), conflict(CanvasFile.Project), failed }

    /// Writes canvas `id` (`d`, last read at rev `base`) to its file. A file saved meanwhile
    /// by another device (a higher rev) comes back as a conflict instead of being overwritten.
    private func writeFile(_ id: String, _ d: CanvasDoc, base: Int) -> WriteResult {
        guard canWrite else { return .failed }
        if !diskRead { readDisk() }
        let sources = FolderSources.shared
        let ref = fileRefs[id]
        if let ref, let data = sources.readCanvas(ref),
           let there = CanvasFile.read(data, file: ref.file, slugForPath: Self.slugForPath),
           there.id == id, there.rev > base {
            return .conflict(there)
        }
        let taken = Set(onDisk.filter { $0.key != id }.map { ($0.value.ref.file as NSString).lastPathComponent.lowercased() })
        let file = "\(CanvasFile.dir)/\(CanvasFile.fileName(d.name, id: id, taken: taken))"
        var out = d
        out.v = CanvasDoc.version
        for i in out.links.indices where out.links[i].source == nil { out.links[i].source = "mac" }
        let project = CanvasFile.Project(id: id, name: out.name, rev: base + 1, updatedAt: CanvasFile.now(), doc: out)
        let paths = sources.itemPaths(slugs: out.cards.map(\.slug))
        guard let data = CanvasFile.data(project, pathFor: { paths[$0] }),
              let written = sources.writeCanvas(data, file: file, in: ref?.folderID, replacing: ref?.file) else { return .failed }
        fileRefs[id] = written
        onDisk[id] = (written, project)
        return .saved(project.rev)
    }

    private func push() async {
        guard canWrite else { return }
        if pushing { queuePush(); return }
        pushing = true
        dirty = false
        defer { pushing = false }
        switch writeFile(currentID, doc, base: rev) {
        case .saved(let r):
            rev = r
            saveLocal()
        case .conflict(let project):
            adopt(project)
            notice = "Canvas changed on another device; showing the latest copy"
        case .failed:
            dirty = true
        }
    }

    // MARK: - Edits

    /// Every edit goes through here: saved locally, pushed soon.
    func change(_ edit: (inout CanvasDoc) -> Void) {
        let before = doc
        edit(&doc)
        guard doc != before else { return }
        saveLocal()
        queuePush()
    }

    /// Drop items at world point `at`. Dropped on or right next to a card, they
    /// line up beside it; otherwise they land centred on the drop point. Nothing
    /// already on the canvas moves (web `addToCanvas`).
    @discardableResult
    func add(_ slugs: [String], at: CGPoint, height: (String) -> CGFloat) -> [String] {
        let fresh = slugs.reduce(into: [String]()) { out, s in
            if !doc.contains(s) && !out.contains(s) { out.append(s) }
        }
        guard !fresh.isEmpty else { return [] }
        let w = CanvasMetrics.cardWidth, gap = CanvasMetrics.cardGap
        change { d in
            let near = Self.nearest(in: d, to: at, within: CanvasMetrics.snapGap, height: height)
            var y: CGFloat?
            for slug in fresh {
                let h = height(slug)
                let x: CGFloat
                if let near {
                    x = at.x > near.x + w / 2 ? near.x + w + gap : near.x - w - gap
                    if y == nil { y = near.y }
                } else {
                    x = (at.x - w / 2).rounded()
                    if y == nil { y = (at.y - h / 2).rounded() }
                }
                let spot = Self.freeSpot(in: d, x: x, y: y ?? 0, h: h, height: height)
                d.cards.append(.init(slug: slug, x: Double(spot.x), y: Double(spot.y)))
                y = spot.y + h + gap
            }
        }
        return fresh
    }

    /// Card menu "Add to Canvas": place it beside what's there (as a grid selection
    /// does), then show the canvas.
    func addFromMenu(_ slug: String, height: CGFloat) {
        addMany([slug], height: { _ in height })
        showOnCanvas(slug)
    }

    /// Grid selection "Add to Canvas": a block of up to four columns right of what's
    /// already there, in one step (web `addMany`). The grid stays.
    @discardableResult
    func addMany(_ slugs: [String], height: (String) -> CGFloat) -> [String] {
        let fresh = slugs.reduce(into: [String]()) { out, s in
            if !doc.contains(s) && !out.contains(s) { out.append(s) }
        }
        guard !fresh.isEmpty else { return [] }
        let w = CanvasMetrics.cardWidth, gap = CanvasMetrics.cardGap
        let box = bounds(height: height)
        let columns = max(1, min(4, Int(Double(fresh.count).squareRoot().rounded(.up))))
        // An empty canvas: under the Senapso card, centred on it (web `addMany`).
        let x0 = box.map { ($0.maxX + 120).rounded() } ?? (-(CGFloat(columns) * w + CGFloat(columns - 1) * gap) / 2).rounded()
        let y0 = box.map { $0.minY.rounded() } ?? (CanvasMetrics.senapsoSize.height / 2 + 120)
        var tops = [CGFloat](repeating: y0, count: columns)
        change { d in
            for slug in fresh {
                let h = height(slug)
                var c = 0
                for i in 1..<columns where tops[i] < tops[c] { c = i }
                let spot = Self.freeSpot(in: d, x: x0 + CGFloat(c) * (w + gap), y: tops[c], h: h, height: height)
                d.cards.append(.init(slug: slug, x: Double(spot.x), y: Double(spot.y)))
                tops[c] = spot.y + h + gap
            }
        }
        return fresh
    }

    /// Card menu "Show on Canvas": switch to the canvas (Free).
    func showOnCanvas(_ slug: String) {
        if viewMode == .grid { viewMode = .canvas }
    }

    /// World bounds of everything on the canvas, the Senapso card included.
    func bounds(height: (String) -> CGFloat) -> CGRect? {
        guard !doc.cards.isEmpty else { return nil }
        let cards = cardBounds(height: height) ?? .null
        return cards.union(Self.senapsoRect(in: doc, cards: cards, height: height))
    }

    private func cardBounds(height: (String) -> CGFloat) -> CGRect? {
        guard !doc.cards.isEmpty else { return nil }
        return doc.cards.reduce(CGRect.null) { box, c in
            box.union(CGRect(x: c.x, y: c.y, width: CanvasMetrics.cardWidth, height: height(c.slug)))
        }
    }

    /// The Senapso card (web canvas.js `senapsoBox`): at the centre of the canvas while
    /// no card covers it, else just above the cards. Never stored in the doc.
    static func senapsoRect(in d: CanvasDoc, cards: CGRect? = nil, height: (String) -> CGFloat) -> CGRect {
        let size = CanvasMetrics.senapsoSize
        let centre = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let clear = centre.insetBy(dx: -40, dy: -40)
        let covered = d.cards.contains { c in
            CGRect(x: c.x, y: c.y, width: CanvasMetrics.cardWidth, height: height(c.slug)).intersects(clear)
        }
        guard covered else { return centre }
        let box = cards ?? d.cards.reduce(CGRect.null) { b, c in
            b.union(CGRect(x: c.x, y: c.y, width: CanvasMetrics.cardWidth, height: height(c.slug)))
        }
        return CGRect(x: (box.midX - size.width / 2).rounded(), y: (box.minY - 120 - size.height - 40).rounded(),
                      width: size.width, height: size.height)
    }

    // MARK: - Named canvases

    /// Known canvases: the files in the folders, plus canvases only this device has
    /// (made before a folder was added; written out once opened), so the menu works offline too.
    func refreshList() async {
        if !isShot { localSlugs = Self.storedDocs().mapValues { $0.cards.map(\.slug) } }
        var list = known
        if canWrite {
            let disk = readDisk()
            let mine = list.filter { disk[$0.id] == nil && ($0.id.hasPrefix("local-") || $0.id == currentID) }
            list = disk.values
                .sorted { ($0.project.updatedAt ?? "") > ($1.project.updatedAt ?? "") }
                .map { CanvasListEntry(id: $0.project.id, name: $0.project.name.isEmpty ? ($0.project.id == Self.libraryID ? "Library canvas" : "Untitled canvas") : $0.project.name,
                                       cards: $0.project.doc.cards.count, slugs: $0.project.doc.cards.map(\.slug)) } + mine
            saveKnown(list)
        }
        if !list.contains(where: { $0.id == Self.libraryID }) {
            list.append(.init(id: Self.libraryID, name: currentID == Self.libraryID ? doc.name : "Library canvas"))
        }
        if let i = list.firstIndex(where: { $0.id == currentID }) {
            list[i].name = doc.name
        } else {
            list.insert(.init(id: currentID, name: doc.name), at: 0)
        }
        canvases = list
        publishForSafari()
    }

    /// Safari's menu, drop shelf and popup (and the share sheet) offer these canvases:
    /// the open one first, then the rest in list order. Screenshot runs share nothing.
    func publishForSafari() {
        guard !isShot else { return }
        var list = canvases.filter { !$0.id.hasPrefix("local-screenshot") }
        if let i = list.firstIndex(where: { $0.id == currentID }) { list.insert(list.remove(at: i), at: 0) }
        SafariSaveInbox.publishCanvases(list.map { .init(id: $0.id, name: $0.name.isEmpty ? "Untitled canvas" : $0.name) })
    }

    // MARK: - Saves from Safari

    /// Put saved items on a canvas without opening it: `id` is a canvas id, or "new" to
    /// make one called `newName`. They land together, to the right of what's there, in up
    /// to four columns, and two or more become one group named `groupName`. Items already
    /// on that canvas stay where they are. Returns the canvas id and name, or nil if it failed.
    func place(_ slugs: [String], in id: String, newName: String?, groupName: String?,
               height: @escaping (String) -> CGFloat) async -> (id: String, name: String)? {
        var target = id
        if id == "new" {
            var fresh = CanvasDoc(name: Self.cleanName(newName) ?? "Untitled canvas")
            fresh.v = CanvasDoc.version
            let (newID, newRev) = makeCanvas(fresh)
            if let data = try? JSONEncoder().encode(Local(rev: newRev, doc: fresh)) {
                try? data.write(to: Self.localURL(for: newID), options: .atomic)
            }
            remember(newID, fresh.name)
            target = newID
        }
        if target == currentID {
            change { Self.lay(slugs, in: &$0, groupName: groupName, height: height) }
            await refreshList()
            return (target, doc.name)
        }
        // Another canvas: edit its file and local copy, leave the open one alone.
        let url = Self.localURL(for: target)
        var local = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Local.self, from: $0) }
        if canWrite {
            readDisk()
            for _ in 0..<2 {
                var base = local ?? Local(rev: 0, doc: CanvasDoc(name: Self.cleanName(newName) ?? "Untitled canvas"))
                if let there = onDisk[target]?.project, there.rev >= base.rev { base = Local(rev: there.rev, doc: there.doc) }
                Self.lay(slugs, in: &base.doc, groupName: groupName, height: height)
                base.doc.v = CanvasDoc.version
                switch writeFile(target, base.doc, base: base.rev) {
                case .saved(let r):
                    base.rev = r
                    local = base
                case .conflict(let there):
                    // Changed elsewhere meanwhile: start again from that copy.
                    local = Local(rev: there.rev, doc: there.doc)
                    continue
                case .failed:
                    local = base  // not writable now: keep it here; the next open writes it
                }
                break
            }
        } else {
            var base = local ?? Local(rev: 0, doc: CanvasDoc(name: "Untitled canvas"))
            Self.lay(slugs, in: &base.doc, groupName: groupName, height: height)
            local = base
        }
        guard let local, let data = try? JSONEncoder().encode(local) else { return nil }
        try? data.write(to: url, options: .atomic)
        remember(target, local.doc.name)
        await refreshList()
        return (target, local.doc.name)
    }

    /// A new canvas: its file in the folder, or, with no folder to write to, this device only.
    private func makeCanvas(_ fresh: CanvasDoc) -> (id: String, rev: Int) {
        guard canWrite else { return ("local-" + CanvasDoc.newID(), 0) }
        let id = CanvasDoc.newID()
        if case .saved(let r) = writeFile(id, fresh, base: 0) { return (id, r) }
        return (id, 0)
    }

    private static func cleanName(_ name: String?) -> String? {
        let n = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? nil : String(n.prefix(80))
    }

    /// The layout for a batch from Safari: shortest-column masonry, right of the canvas.
    static func lay(_ slugs: [String], in d: inout CanvasDoc, groupName: String?,
                    height: (String) -> CGFloat) {
        let fresh = slugs.reduce(into: [String]()) { out, s in
            if !d.contains(s) && !out.contains(s) { out.append(s) }
        }
        guard !fresh.isEmpty else { return }
        let w = CanvasMetrics.cardWidth, gap = CanvasMetrics.cardGap
        var left: CGFloat = 0, top: CGFloat = 0
        if !d.cards.isEmpty {
            left = CGFloat(d.cards.map { $0.x }.max() ?? 0) + w + 160
            top = CGFloat(d.cards.map { $0.y }.min() ?? 0)
        }
        let columns = min(4, fresh.count)
        var bottoms = [CGFloat](repeating: top, count: columns)
        for slug in fresh {
            let col = bottoms.indices.min { bottoms[$0] < bottoms[$1] } ?? 0
            let x = (left + CGFloat(col) * (w + gap)).rounded()
            d.cards.append(.init(slug: slug, x: Double(x), y: Double(bottoms[col].rounded())))
            bottoms[col] += height(slug) + gap
        }
        if fresh.count >= 2 {
            let name = cleanName(groupName) ?? "From Safari"
            d.groups.append(.init(id: CanvasDoc.newID(), name: String(name.prefix(40)), slugs: fresh))
        }
    }

    /// Open another canvas. Pending edits to this one are saved first.
    func switchTo(_ id: String) async {
        guard id != currentID else { return }
        await flush()
        currentID = id
        if show != Self.allID || arrange == .free { show = id }
        if !isShot { UserDefaults.standard.set(id, forKey: Self.currentKey) }
        dirty = false
        loadLocal()
        await pull()
        if let i = canvases.firstIndex(where: { $0.id == id }) { canvases[i].name = doc.name }
        publishForSafari()
    }

    /// A new empty canvas, or a copy of this one ("Save as a new canvas").
    func newCanvas(copy: Bool) async {
        await flush()
        var fresh = copy ? doc : CanvasDoc(name: "Untitled canvas")
        fresh.name = copy ? "\(doc.name.isEmpty ? "Canvas" : doc.name) copy" : "Untitled canvas"
        fresh.v = CanvasDoc.version
        let (id, newRev) = makeCanvas(fresh)
        if let data = try? JSONEncoder().encode(Local(rev: newRev, doc: fresh)) {
            try? data.write(to: Self.localURL(for: id), options: .atomic)
        }
        remember(id, fresh.name)
        await switchTo(id)
        notice = copy ? "Saved as a new canvas" : nil
        await refreshList()
    }

    func rename(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, n != doc.name else { return }
        change { $0.name = n }
        remember(currentID, n)
        if let i = canvases.firstIndex(where: { $0.id == currentID }) { canvases[i].name = n }
        publishForSafari()
    }

    /// Delete this canvas (never the library one) and go back to the library canvas.
    func deleteCurrent() async {
        guard currentID != Self.libraryID else { return }
        let id = currentID
        pushTask?.cancel()
        dirty = false
        if canWrite, let ref = fileRefs[id] { FolderSources.shared.trashCanvas(ref) }
        fileRefs[id] = nil
        onDisk[id] = nil
        try? FileManager.default.removeItem(at: Self.localURL(for: id))
        remember(id, nil, drop: true)
        await switchTo(Self.libraryID)
        notice = "Canvas deleted"
        await refreshList()
    }

    private func flush() async {
        guard dirty else { return }
        pushTask?.cancel()
        await push()
    }

    private var known: [CanvasListEntry] {
        guard let data = UserDefaults.standard.data(forKey: Self.listKey) else { return [] }
        return (try? JSONDecoder().decode([CanvasListEntry].self, from: data)) ?? []
    }

    private func saveKnown(_ list: [CanvasListEntry]) {
        guard !isShot else { return }
        let slim = list.prefix(100).map { CanvasListEntry(id: $0.id, name: $0.name) }
        if let data = try? JSONEncoder().encode(Array(slim)) { UserDefaults.standard.set(data, forKey: Self.listKey) }
    }

    func remember(_ id: String, _ name: String?, drop: Bool = false) {
        var list = known.filter { $0.id != id }
        if !drop { list.insert(.init(id: id, name: name ?? "Untitled canvas"), at: 0) }
        saveKnown(list)
        if drop { canvases.removeAll { $0.id == id } }
    }

    // MARK: - Placement helpers

    private struct Near { let x: CGFloat; let y: CGFloat }

    private static func nearest(in d: CanvasDoc, to p: CGPoint, within gap: CGFloat,
                                height: (String) -> CGFloat) -> Near? {
        var best: (Near, CGFloat)?
        for c in d.cards {
            let x = CGFloat(c.x), y = CGFloat(c.y), h = height(c.slug)
            let dx = max(0, x - p.x, p.x - (x + CanvasMetrics.cardWidth))
            let dy = max(0, y - p.y, p.y - (y + h))
            let dist = hypot(dx, dy)
            if dist <= gap, best == nil || dist < best!.1 { best = (Near(x: x, y: y), dist) }
        }
        return best?.0
    }

    /// Step down past any card in the way (web `freeSpot`).
    private static func freeSpot(in d: CanvasDoc, x: CGFloat, y: CGFloat, h: CGFloat,
                                 height: (String) -> CGFloat) -> CGPoint {
        var y = y
        let w = CanvasMetrics.cardWidth
        for _ in 0..<40 {
            let probe = CGRect(x: x - 10, y: y - 10, width: w + 20, height: h + 20)
            let hits = d.cards.filter {
                probe.intersects(CGRect(x: $0.x, y: $0.y, width: w, height: height($0.slug)))
            }
            guard !hits.isEmpty else { return CGPoint(x: x, y: y) }
            y = hits.map { CGFloat($0.y) + height($0.slug) }.max()! + CanvasMetrics.cardGap
        }
        return CGPoint(x: x, y: y)
    }
}

/// One canvas in the doc menu.
nonisolated struct CanvasListEntry: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var cards: Int? = nil
    /// The view's saves as the server listed them (not kept between launches).
    var slugs: [String]? = nil
}

