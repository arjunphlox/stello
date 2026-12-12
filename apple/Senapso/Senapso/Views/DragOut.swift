import Foundation
import ImageIO
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
import VisionKit
#endif

/// Drag a save out of Senapso as its real picture file (Finder basics, Dec 6 2026): into
/// Figma, Mail, Messages, Finder or Files. The file is the cover in the folder, as it is
/// stored there; a save whose picture is only in the library is written out as it is kept.
/// The save's link rides along, for apps that take a link and not a file.
/// Web twin: `dragOut` in timegrid.js.
enum DragOut {
    /// Whether a save has a picture to drag out.
    @MainActor static func canDrag(_ item: Item) -> Bool {
        FolderCovers.shared.has(item.id) || item.coverImage?.hasRenderableCoverData == true
    }

    @MainActor static func provider(for item: Item) -> NSItemProvider {
        let name = fileName(item.title.isEmpty ? item.displayLink : item.title)
        let link = item.sourceURL.flatMap(URL.init(string:)).flatMap { $0.scheme?.hasPrefix("http") == true ? $0 : nil }
        if let url = FolderCovers.shared.url(for: item.id) { return makeProvider(file: url, data: nil, name: name, link: link) }
        let data = item.coverImage?.data
        return makeProvider(file: nil, data: data?.isEmpty == false ? data : nil, name: name, link: link)
    }

    /// Marks a drag that started in Senapso, so letting go over Senapso itself does nothing
    /// (it would otherwise import the picture again or add it to another save).
    nonisolated static let marker = "com.arjunphlox.senapso.drag-out"

    nonisolated static func fromSenapso(_ providers: [NSItemProvider]) -> Bool {
        providers.contains { $0.hasItemConformingToTypeIdentifier(marker) }
    }

    /// Off the main actor: the system asks for the file on a thread of its own.
    nonisolated private static func makeProvider(file: URL?, data: Data?, name: String, link: URL?) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = name
        if let file {
            let type = UTType(filenameExtension: file.pathExtension) ?? .image
            // A copy, so the folder's file is never handed to another app to change or move.
            provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all) { done in
                do { done(try copyOut(file, as: name + "." + file.pathExtension), false, nil) } catch { done(nil, false, error) }
                return nil
            }
        } else if let data {
            let type = imageType(data) ?? .image
            let ext = type.preferredFilenameExtension ?? "img"
            provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all) { done in
                do { done(try write(data, as: name + "." + ext), false, nil) } catch { done(nil, false, error) }
                return nil
            }
        }
        if let link { provider.registerObject(link as NSURL, visibility: .all) }
        provider.registerDataRepresentation(forTypeIdentifier: marker, visibility: .ownProcess) { done in
            done(Data(), nil)
            return nil
        }
        return provider
    }

    /// The picture as a file in the temporary folder, made now (the Mac's drag needs it at
    /// once). Cover files are already on this device (`FolderCovers` brings them here).
    @MainActor static func fileNow(for item: Item) -> URL? {
        let name = fileName(item.title.isEmpty ? item.displayLink : item.title)
        if let url = FolderCovers.shared.url(for: item.id) {
            return try? copyOut(url, as: name + "." + url.pathExtension)
        }
        guard let data = item.coverImage?.data, !data.isEmpty else { return nil }
        let ext = imageType(data)?.preferredFilenameExtension ?? "img"
        return try? write(data, as: name + "." + ext)
    }

    /// The title as a file name: no slashes or colons, at most 80 letters.
    nonisolated static func fileName(_ title: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>\n\r\t")
        let clean = title.components(separatedBy: bad).joined(separator: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let short = String(clean.prefix(80)).trimmingCharacters(in: .whitespaces)
        return short.isEmpty || short.hasPrefix(".") ? "Senapso picture" : short
    }

    nonisolated private static func imageType(_ data: Data) -> UTType? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), let id = CGImageSourceGetType(src) else { return nil }
        return UTType(id as String)
    }

    /// A fresh folder per drag in the temporary folder, so two saves with one title don't clash.
    nonisolated private static func outFolder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SenapsoDrag", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    nonisolated private static func copyOut(_ url: URL, as name: String) throws -> URL {
        let out = try outFolder().appendingPathComponent(name)
        var failure: Error?
        var coordError: NSError?
        // Coordinated, like every folder read: iCloud brings the file here first if it must.
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { from in
            do { try FileManager.default.copyItem(at: from, to: out) } catch { failure = error }
        }
        if let error = coordError ?? failure { throw error }
        return out
    }

    nonisolated private static func write(_ data: Data, as name: String) throws -> URL {
        let out = try outFolder().appendingPathComponent(name)
        try data.write(to: out)
        return out
    }
}

#if os(iOS)
/// iPad and iPhone: the card's own drag, which lifts after a hold, beside its menu.
struct DragOutModifier: ViewModifier {
    let item: Item

    func body(content: Content) -> some View {
        if item.modelContext != nil, DragOut.canDrag(item) {
            content.onDrag { DragOut.provider(for: item) }
        } else {
            content
        }
    }
}
#endif

#if os(macOS)
/// Mac: hold a card or the open picture still for a moment, then drag, and the picture
/// file goes with the pointer (Arjun chose hold-then-drag, Dec 6 2026). A quick drag
/// still pans the canvas or moves a card in Free. Live Text and lift-out keep their own
/// drags in the detail view. iPad and iPhone use the card's own `.onDrag`, which lifts
/// after a hold beside its menu, as in Photos.
struct CanvasDragOutMonitor: NSViewRepresentable {
    /// The save under a point (top-left, in the canvas's space), or nil.
    let pick: (CGPoint) -> Item?

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.pick = pick
        return view
    }

    func updateNSView(_ view: MonitorView, context: Context) { view.pick = pick }

    static func dismantleNSView(_ view: MonitorView, coordinator: ()) { view.stop() }

    final class MonitorView: NSView, NSDraggingSource {
        /// How long the pointer must rest before a drag takes the file (seconds).
        static let hold: TimeInterval = 0.35
        var pick: ((CGPoint) -> Item?)?
        private var monitor: Any?
        private var pending: (time: TimeInterval, at: NSPoint, item: Item)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
                let consumed = MainActor.assumeIsolated { self?.handle(event) ?? false }
                return consumed ? nil : event
            }
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard event.window === window else { return false }
            switch event.type {
            case .leftMouseDown:
                pending = nil
                guard event.clickCount == 1, event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty else { return false }
                let p = convert(event.locationInWindow, from: nil)
                guard bounds.contains(p), !onLiveText(event.locationInWindow) else { return false }
                let top = CGPoint(x: p.x, y: isFlipped ? p.y : bounds.height - p.y)
                if let item = pick?(top), DragOut.canDrag(item) { pending = (event.timestamp, event.locationInWindow, item) }
                return false
            case .leftMouseDragged:
                guard let wait = pending else { return false }
                let moved = hypot(event.locationInWindow.x - wait.at.x, event.locationInWindow.y - wait.at.y)
                if event.timestamp - wait.time < Self.hold {
                    if moved >= 4 { pending = nil }   // a quick drag: the canvas pans or the card moves
                    return false
                }
                guard moved >= 3 else { return false }
                pending = nil
                return begin(wait.item, event)
            default:
                pending = nil
                return false
            }
        }

        /// Text or a subject under the pointer in the detail view: Live Text drags it itself.
        private func onLiveText(_ point: NSPoint) -> Bool {
            var v = window?.contentView?.hitTest(point)
            while let view = v {
                if view is ImageAnalysisOverlayView { return true }
                v = view.superview
            }
            return false
        }

        private func begin(_ item: Item, _ event: NSEvent) -> Bool {
            guard let file = DragOut.fileNow(for: item) else { return false }
            let drag = NSDraggingItem(pasteboardWriter: file as NSURL)
            let picture = NSImage(contentsOf: file) ?? NSWorkspace.shared.icon(forFile: file.path)
            let side: CGFloat = 120
            let size = picture.size.width > 0 && picture.size.height > 0
                ? (picture.size.width >= picture.size.height
                    ? NSSize(width: side, height: side * picture.size.height / picture.size.width)
                    : NSSize(width: side * picture.size.width / picture.size.height, height: side))
                : NSSize(width: side, height: side)
            let at = convert(event.locationInWindow, from: nil)
            drag.setDraggingFrame(NSRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height), contents: picture)
            beginDraggingSession(with: [drag], event: event, source: self)
            return true
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            context == .outsideApplication ? .copy : []
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
#endif
