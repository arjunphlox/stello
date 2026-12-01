import AppIntents
import Foundation
import SwiftData
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// "Save to Stello": one save action for everything outside the app window (Shortcuts,
/// Siri, Spotlight, the Action button, and later the Control Centre button). It runs inside
/// the app, in the background, so the save writes its file into the folder that takes new
/// saves and syncs through iCloud straight away. Given nothing, it saves what was copied.
struct SaveToStelloIntent: AppIntent {
    static let title: LocalizedStringResource = "Save to Stello"
    static let description = IntentDescription(
        "Saves links, text or pictures into Stello. Given nothing, it saves what you copied."
    )
    static let openAppWhenRun = false

    @Parameter(title: "Link")
    var link: URL?

    @Parameter(title: "Text")
    var text: String?

    @Parameter(title: "Pictures", supportedContentTypes: [.image])
    var pictures: [IntentFile]?

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$link) to Stello") {
            \.$text
            \.$pictures
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        var inputs: [CaptureInput] = []
        if let link { inputs.append(.url(link)) }
        if let text { inputs += CaptureService.classify(text: text) }
        for file in pictures ?? [] where !file.data.isEmpty { inputs.append(.image(file.data)) }
        if inputs.isEmpty { inputs = QuickSave.clipboard() }
        guard !inputs.isEmpty else {
            return .result(dialog: "Nothing to save. Copy a link, some text or a picture first.")
        }
        let items = try await QuickSave.save(inputs)
        let first = items.first?.title ?? ""
        return .result(dialog: items.count == 1 ? "Saved \(first) to Stello." : "Saved \(items.count) items to Stello.")
    }
}

/// Saves made outside a window: capture, then write the file at once (the folder writer
/// that follows SwiftData history may not be running when the app was opened just for this).
@MainActor
enum QuickSave {
    enum Failure: LocalizedError {
        case notReady
        var errorDescription: String? { "Stello isn't ready yet. Open it once, then try again." }
    }

    /// What's on the clipboard, as capture inputs: a picture, else links, else text.
    static func clipboard() -> [CaptureInput] {
        #if os(macOS)
        let board = NSPasteboard.general
        if let data = board.data(forType: .png) ?? board.data(forType: .tiff).flatMap(pngData) { return [.image(data)] }
        if let url = board.string(forType: .URL).flatMap(URL.init(string:)) { return [.url(url)] }
        if let s = board.string(forType: .string) { return CaptureService.classify(text: s) }
        return []
        #else
        let board = UIPasteboard.general
        if board.hasImages, let image = board.image, let data = image.jpegData(compressionQuality: 0.9) { return [.image(data)] }
        if board.hasURLs, let url = board.url { return [.url(url)] }
        if board.hasStrings, let s = board.string { return CaptureService.classify(text: s) }
        return []
        #endif
    }

    #if os(macOS)
    private static func pngData(_ tiff: Data) -> Data? {
        NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    }
    #endif

    /// Saves each input, writes its file, and returns the items (an already-saved link
    /// returns the item it already is).
    static func save(_ inputs: [CaptureInput]) async throws -> [Item] {
        guard let container = StelloStore.live else { throw Failure.notReady }
        let context = container.mainContext
        var items: [Item] = []
        for input in inputs.prefix(20) {
            switch input {
            case .url(let url): items.append(try await CaptureService.captureURL(url, context: context))
            case .text(let t): items.append(try CaptureService.captureText(t, context: context))
            case .image(let data): items.append(try CaptureService.captureImage(data, context: context))
            }
        }
        let sources = FolderSources.shared
        if sources.canWrite {
            for item in items { sources.write(item) }
        }
        return items
    }
}

/// Puts "Save to Stello" in Shortcuts, Spotlight and Siri without any set-up.
struct StelloShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SaveToStelloIntent(),
            phrases: [
                "Save to \(.applicationName)",
                "Save this to \(.applicationName)",
                "Save what I copied to \(.applicationName)",
            ],
            shortTitle: "Save to Stello",
            systemImageName: "tray.and.arrow.down"
        )
    }
}
