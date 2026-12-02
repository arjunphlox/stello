import AppIntents
import Foundation
#if os(iOS) && !STELLO_WIDGETS
import UIKit
#endif

/// The Control Centre button: saves what was copied, in one tap. iPhone and iPad don't let an
/// app read what was copied from the background, so there Stello comes forward, saves, and
/// shows "Saved"; the Mac saves without opening anything.
/// Compiled into the app and the widget extension (the control needs to name it). With the
/// intent in both, the system runs it in the app, which can write the folder file and sync;
/// the extension's copy never saves anything itself.
struct SaveCopiedIntent: AppIntent {
    static let title: LocalizedStringResource = "Save What I Copied"
    static let description = IntentDescription("Saves the link, text or picture you copied into Stello.")
    #if os(iOS)
    static let openAppWhenRun = true
    #else
    static let openAppWhenRun = false
    #endif
    /// "Save to Stello" already covers Shortcuts and Siri.
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        #if !STELLO_WIDGETS
        try await Self.saveClipboard()
        #endif
        return .result()
    }
}

#if !STELLO_WIDGETS
extension SaveCopiedIntent {
    enum Failure: LocalizedError {
        case nothingCopied
        var errorDescription: String? { "Nothing to save. Copy a link, some text or a picture first." }
    }

    @MainActor
    static func saveClipboard() async throws {
        #if os(iOS)
        // The clipboard opens to the app only once it is on screen.
        for _ in 0..<40 where UIApplication.shared.applicationState != .active {
            try? await Task.sleep(for: .milliseconds(50))
        }
        #endif
        let inputs = QuickSave.clipboard()
        guard !inputs.isEmpty else {
            WidgetLinks.shared.notice = Failure.nothingCopied.errorDescription
            throw Failure.nothingCopied
        }
        let items = try await QuickSave.save(inputs)
        WidgetLinks.shared.notice = items.count == 1 ? "Saved" : "Saved \(items.count) items"
    }
}
#endif
