import SwiftUI
import WidgetKit

/// Every Senapso widget and control lives in this one extension (shared with the
/// "save from anywhere" work: its Lock Screen widget adds a line here).
@main
struct SenapsoWidgetBundle: WidgetBundle {
    init() { WidgetStyle.registerFonts() }

    var body: some Widget {
        ViewPicturesWidget()
        #if os(iOS)
        OpenSenapsoLockWidget()
        #endif
    }
}
