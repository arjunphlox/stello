#if os(macOS)
import AppKit
import ServiceManagement
import UniformTypeIdentifiers
import os

/// The Senapso icon in the Mac menu bar. Drop a link, some text or a picture on it and it is
/// saved into Senapso (the item file is written to the new-saves folder at once, through
/// `QuickSave`). A click opens a small menu: save what you copied, import a photo or scan
/// from the iPhone (Continuity Camera), open Senapso, and whether Senapso opens at login so the
/// icon is always there.
///
/// The drop works on the status item's own window: it is registered for drags and this
/// object, its delegate, answers them. Clicks still go to the button, so the menu works.
@MainActor
final class MenuBarDropZone: NSObject, NSWindowDelegate, NSDraggingDestination, NSMenuDelegate, NSServicesMenuRequestor {
    static let shared = MenuBarDropZone()
    private static let log = Logger(subsystem: "com.arjunphlox.Senapso", category: "MenuBarDrop")

    private var statusItem: NSStatusItem?
    private var resetTask: Task<Void, Never>?
    private var openAtLoginItem: NSMenuItem?

    private enum Look {
        case idle, over, saving, done, failed
        var symbol: String {
            switch self {
            case .idle: "tray.and.arrow.down"
            case .over: "tray.and.arrow.down.fill"
            case .saving: "ellipsis"
            case .done: "checkmark"
            case .failed: "exclamationmark.triangle"
            }
        }
    }

    func install() {
        guard statusItem == nil, !AppIdentity.isDevOrTestRun else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "SenapsoDropZone"
        statusItem = item
        show(.idle)
        item.button?.toolTip = "Drop a link, text or picture here to save it to Senapso"
        item.menu = makeMenu()
        // Open at login starts on, once, so the icon is there after a restart; the menu
        // turns it off.
        let firstRunKey = "menuBar.openAtLoginSet"
        if !UserDefaults.standard.bool(forKey: firstRunKey) {
            UserDefaults.standard.set(true, forKey: firstRunKey)
            LoginLaunch.set(true)
        }
        if let window = item.button?.window {
            window.registerForDraggedTypes(MenuBarDrop.acceptedTypes)
            window.delegate = self
        }
    }

    // MARK: Menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: "Save what I copied", action: #selector(saveClipboard), keyEquivalent: "").target = self
        // Continuity Camera: macOS fills this item with the iPhone/iPad and its "Take Photo"
        // and "Scan Documents" choices; the picture comes back through `readSelection`.
        let camera = NSMenuItem(title: "Import from iPhone", action: nil, keyEquivalent: "")
        camera.identifier = NSMenuItem.importFromDeviceIdentifier
        menu.addItem(camera)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open Senapso", action: #selector(openSenapso), keyEquivalent: "").target = self
        let login = NSMenuItem(title: "Open at login", action: #selector(toggleOpenAtLogin), keyEquivalent: "")
        login.target = self
        openAtLoginItem = login
        menu.addItem(login)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        openAtLoginItem?.state = LoginLaunch.isOn ? .on : .off
    }

    @objc private func saveClipboard() {
        save(QuickSave.clipboard(), emptyNote: "Nothing copied to save")
    }

    @objc private func openSenapso() {
        NSApp.unhide(nil)
        NSApp.activate()
        if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        }
    }

    @objc private func toggleOpenAtLogin() {
        LoginLaunch.set(!LoginLaunch.isOn)
    }

    // MARK: Continuity Camera

    /// Asked through the app delegate: Senapso takes pictures back from the iPhone.
    func requestor(sendType: NSPasteboard.PasteboardType?, returnType: NSPasteboard.PasteboardType?) -> Any? {
        guard sendType == nil, let returnType, MenuBarDrop.imageTypes.contains(returnType) else { return nil }
        return self
    }

    func readSelection(from pboard: NSPasteboard) -> Bool {
        let inputs = MenuBarDrop.inputs(from: pboard)
        guard !inputs.isEmpty else { return false }
        save(inputs, emptyNote: nil)
        return true
    }

    func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool { false }

    // MARK: Drops

    func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        let types = sender.draggingPasteboard.types?.map(\.rawValue).joined(separator: ", ") ?? "none"
        Self.log.info("Drag entered with \(types, privacy: .public)")
        guard MenuBarDrop.canSave(sender.draggingPasteboard) else { return [] }
        show(.over)
        return operation(for: sender)
    }

    /// The window asks again as the drag moves; without an answer it turns the drop down.
    func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        MenuBarDrop.canSave(sender.draggingPasteboard) ? operation(for: sender) : []
    }

    /// Copy when the source allows it; some apps only offer generic, link or move.
    private func operation(for sender: any NSDraggingInfo) -> NSDragOperation {
        let allowed = sender.draggingSourceOperationMask
        for op: NSDragOperation in [.copy, .generic, .link, .move] where allowed.contains(op) { return op }
        return .copy
    }

    func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool { true }

    func draggingExited(_ sender: (any NSDraggingInfo)?) {
        show(.idle)
    }

    func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let inputs = MenuBarDrop.inputs(from: sender.draggingPasteboard)
        Self.log.info("Drop with \(inputs.count, privacy: .public) things to save")
        guard !inputs.isEmpty else { flash(.failed, note: "Nothing here Senapso can save"); return false }
        save(inputs, emptyNote: nil)
        return true
    }

    // MARK: Saving

    private func save(_ inputs: [CaptureInput], emptyNote: String?) {
        guard !inputs.isEmpty else {
            flash(.failed, note: emptyNote ?? "Nothing to save")
            return
        }
        show(.saving)
        Task {
            do {
                let items = try await QuickSave.save(inputs)
                let note = items.count == 1 ? "Saved \(items[0].title) to Senapso" : "Saved \(items.count) items to Senapso"
                flash(.done, note: note)
            } catch {
                Self.log.error("Menu bar save failed: \(error.localizedDescription, privacy: .public)")
                flash(.failed, note: error.localizedDescription)
            }
        }
    }

    /// Shows a result on the icon for a moment (the tooltip carries the words), then idles.
    private func flash(_ look: Look, note: String) {
        show(look)
        statusItem?.button?.toolTip = note
        resetTask?.cancel()
        resetTask = Task {
            try? await Task.sleep(for: .seconds(look == .failed ? 4 : 2))
            guard !Task.isCancelled else { return }
            show(.idle)
            statusItem?.button?.toolTip = "Drop a link, text or picture here to save it to Senapso"
        }
    }

    private func show(_ look: Look) {
        let image = NSImage(systemSymbolName: look.symbol, accessibilityDescription: "Senapso")
        image?.isTemplate = true
        statusItem?.button?.image = image
        statusItem?.button?.highlight(look == .over)
    }
}

/// Turning what was dropped (or copied) into capture inputs. Files from Finder: pictures
/// are saved as pictures and Markdown or text files as notes. Then picture data, then web
/// addresses, then plain text (any web addresses in it become their own saves).
@MainActor
enum MenuBarDrop {
    /// Picture formats, in the order they are taken (TIFF is turned into PNG).
    static let imageTypes: [NSPasteboard.PasteboardType] = [
        .png, NSPasteboard.PasteboardType(UTType.jpeg.identifier), NSPasteboard.PasteboardType(UTType.heic.identifier), .tiff,
    ]
    static let acceptedTypes: [NSPasteboard.PasteboardType] = [.fileURL, .URL, .string] + imageTypes

    static func canSave(_ board: NSPasteboard) -> Bool {
        board.canReadItem(withDataConformingToTypes: acceptedTypes.map(\.rawValue))
    }

    static func inputs(from board: NSPasteboard) -> [CaptureInput] {
        let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !files.isEmpty { return files.compactMap(fileInput) }
        if let data = imageData(board) { return [.image(data)] }
        let links = (board.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? [])
            .filter { $0.scheme == "http" || $0.scheme == "https" }
        if !links.isEmpty { return links.map { .url($0) } }
        if let text = board.string(forType: .string) { return CaptureService.classify(text: text) }
        return []
    }

    private static func fileInput(_ url: URL) -> CaptureInput? {
        switch DropImportValidation.classify(url: url) {
        case .image:
            return (try? Data(contentsOf: url)).map { .image($0) }
        case .markdown, .plainText:
            guard let text = DropImportValidation.readText(from: url)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return nil }
            return .text(String(text.prefix(DropImportValidation.maxTextCharacters)))
        case .video, nil:
            return nil
        }
    }

    private static func imageData(_ board: NSPasteboard) -> Data? {
        for type in imageTypes {
            guard let data = board.data(forType: type) else { continue }
            return type == .tiff ? pngData(data) : data
        }
        return nil
    }

    static func pngData(_ tiff: Data) -> Data? {
        NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    }
}

/// "Open at login": Senapso starts hidden at login, so the menu bar icon is always there.
@MainActor
enum LoginLaunch {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Senapso: open at login change failed: \(error)")
        }
    }

    /// True when macOS opened Senapso as a login item (then it stays out of the way).
    static var launchedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent else { return false }
        return event.eventID == UInt32(kAEOpenApplication)
            && event.paramDescriptor(forKeyword: UInt32(keyAEPropData))?.enumCodeValue == UInt32(keyAELaunchedAsLogInItem)
    }
}
#endif
