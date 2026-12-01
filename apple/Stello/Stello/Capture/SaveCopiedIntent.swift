import AppIntents
import Foundation

/// The Control Centre button: saves what was copied, in one tap, without opening Stello.
/// Compiled into the app and the widget extension (the control needs to name it). With the
/// intent in both, the system runs it in the app, which can write the folder file and sync;
/// the extension's copy never saves anything itself.
struct SaveCopiedIntent: AppIntent {
    static let title: LocalizedStringResource = "Save What I Copied"
    static let description = IntentDescription("Saves the link, text or picture you copied into Stello.")
    static let openAppWhenRun = false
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
        let inputs = QuickSave.clipboard()
        guard !inputs.isEmpty else { throw Failure.nothingCopied }
        _ = try await QuickSave.save(inputs)
    }
}
#endif
