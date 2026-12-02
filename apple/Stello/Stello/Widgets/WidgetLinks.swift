import Foundation
import Observation

/// Opens what the widget was tapped on: `stello://item/<slug>` shows that save in the
/// calendar's detail view.
@MainActor @Observable
final class WidgetLinks {
    static let shared = WidgetLinks()

    /// A save to open in the detail view. The calendar takes it and sets it back to nil.
    var openSlug: String?

    /// Returns false for links that aren't Stello's (files dropped on the app, say).
    func handle(_ url: URL) -> Bool {
        guard let link = WidgetCache.parse(url) else { return url.scheme == AppIdentity.urlScheme }
        switch link {
        case .item(let slug):
            let store = CanvasStore.shared
            store.viewMode = .grid
            // A save outside the view on screen: show All so the calendar can open it.
            if store.show != CanvasStore.allID, !store.slugs.contains(slug) { store.show = CanvasStore.allID }
            openSlug = slug
        }
        return true
    }
}
