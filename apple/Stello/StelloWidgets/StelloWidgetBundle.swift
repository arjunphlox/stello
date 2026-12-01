import SwiftUI
import WidgetKit

/// Every Stello widget and control lives in this one extension (shared with the
/// "save from anywhere" work: its Lock Screen widget and Control Centre button add a
/// line here).
@main
struct StelloWidgetBundle: WidgetBundle {
    init() { WidgetStyle.registerFonts() }

    var body: some Widget {
        OnThisDayWidget()
        // PinnedCanvasWidget() is paused until the calendar and Constellation merge into
        // one Canvas (Arjun, Dec 1); its code and cache stay so it can come back.
    }
}
