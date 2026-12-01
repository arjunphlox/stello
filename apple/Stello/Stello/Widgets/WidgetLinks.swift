import Foundation
import Observation

/// Opens what the widget was tapped on: `stello://item/<slug>` shows that save in the
/// calendar's detail view.
@MainActor @Observable
final class WidgetLinks {
    static let shared = WidgetLinks()

    /// A save to open in the detail view. The calendar takes it and sets it back to nil.
    var openSlug: String?
    /// The Lock Screen widget asked for the add screen. ContentView opens it and sets it back.
    var openCapture = false

    /// Returns false for links that aren't Stello's (files dropped on the app, say).
    func handle(_ url: URL) -> Bool {
        guard let link = WidgetCache.parse(url) else { return url.scheme == "stello" }
        switch link {
        case .item(let slug):
            CanvasStore.shared.viewMode = .grid
            openSlug = slug
        case .capture:
            openCapture = true
        }
        return true
    }
}
