import Foundation
import Observation

/// Opens what a widget was tapped on: `stello://item/<slug>` shows that save in the
/// calendar's detail view, `stello://canvas/<id>` opens that canvas.
@MainActor @Observable
final class WidgetLinks {
    static let shared = WidgetLinks()

    /// A save to open in the detail view. The calendar takes it and sets it back to nil.
    var openSlug: String?

    /// Returns false for links that aren't Stello's (files dropped on the app, say).
    func handle(_ url: URL) -> Bool {
        guard let link = WidgetCache.parse(url) else { return url.scheme == "stello" }
        let store = CanvasStore.shared
        switch link {
        case .item(let slug):
            store.viewMode = .grid
            openSlug = slug
        case .canvas(let id):
            Task {
                await store.switchTo(id)
                store.viewMode = .canvas
            }
        }
        return true
    }
}
