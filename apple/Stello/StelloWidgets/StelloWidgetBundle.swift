import SwiftUI
import WidgetKit

/// Every Stello widget and control lives in this one extension (shared with the
/// "save from anywhere" work: its Lock Screen widget and Control Centre button add a
/// line here).
@main
struct StelloWidgetBundle: WidgetBundle {
    init() { WidgetStyle.registerFonts() }

    var body: some Widget {
        ViewPicturesWidget()
        SaveCopiedControl()
        #if os(iOS)
        AddToStelloLockWidget()
        #endif
    }
}
