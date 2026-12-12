import CoreGraphics
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Shared layout constants — mirrors web `.content-inner` / `.header` from `style.css`.
enum SenapsoLayout {
    /// Popovers from the bottom bar (Settings, Add, not saved) open above it. On iPad an
    /// arrow on the popover's top edge put it below the bar, off the screen (Dec 5 2026).
    /// The Mac keeps the edge it had.
    #if os(macOS)
    static let bottomBarPopoverEdge: Edge = .top
    #else
    static let bottomBarPopoverEdge: Edge = .bottom
    #endif

    /// Edge gutter: 12 on every side and size (Arjun, Dec 3 2026: more room for
    /// content; was 20). Kept as a function of width for callers.
    static var gutter: CGFloat = 12
    static func gutter(forWidth width: CGFloat) -> CGFloat { 12 }
    /// Gap between grid cards — the web's masonry gap (24 above 768pt, else 12).
    static var cardGap: CGFloat = 12
    static func cardGap(forWidth width: CGFloat) -> CGFloat { width > 768 ? 24 : 12 }
    /// Sets both for a window width; call before layout reads them.
    static func applyWidth(_ width: CGFloat) {
        let g = gutter(forWidth: width), c = cardGap(forWidth: width)
        if gutter != g { gutter = g }
        if cardGap != c { cardGap = c }
    }

    /// Window edge inset — every outer edge (header, content, panel, bottom bar).
    static var windowInset: CGFloat { gutter }
    /// Gap below the header before scroll content begins.
    static let sectionGap: CGFloat = 12
    /// Web `.header { border-radius: 12px }`.
    static let headerCornerRadius: CGFloat = 12
    static let panelCornerRadius: CGFloat = 12
    static let columnGap: CGFloat = 12
    /// Horizontal clip slack around the grid so the 4pt outset selection ring on
    /// edge cards stays visible while the cards sit flush with the header edges.
    static let gridRingClipOutset: CGFloat = 6
    /// Web `.header { min-height: 120px }` — fixed card height on native (do not grow with window).
    static let headerMinHeight: CGFloat = 120
    static let headerHeight: CGFloat = 120
    /// Web `.header { padding: 12px }` on all sides.
    static let headerPadding: CGFloat = 12
    /// Web `.header h1 { font-size: 3rem }` → 48pt.
    static let headerTitleSize: CGFloat = 48
    /// Web `.header-count { font-size: 0.85rem }` → ~13.6pt at 16px root.
    static let headerCountSize: CGFloat = 13.6
    /// Web `.header-count { padding-left: 4px }`.
    static let headerCountSpacing: CGFloat = 4
    /// Superscript lift for the item tally (web `<sup>` above cap-height).
    static let headerCountBaselineOffset: CGFloat = 14
    /// macOS: leading gutter inside accent header so wordmark clears native traffic lights.
    static let macTitleBarLeadingInset: CGFloat = 78
    /// Calendar (time grid) on Mac: no frame line. Saves fill a box 12 from the sides
    /// and 12 above the bottom bar; the top toolbar sits 12 from the window top (Arjun,
    /// Dec 3 2026: 12 everywhere, was 20). The window buttons start 12 in, centred on
    /// the toolbar's pills; the time pill starts 17 after them (Safari's gap).
    static let calendarFrameInset: CGFloat = 12
    static let calendarFrameRadius: CGFloat = 12
    /// Where the window buttons start: on the frame's left edge.
    static let calendarButtonsX: CGFloat = 12
    /// The bottom bar: 12 from the sides (in line with the frame), 12 from the bottom.
    static let calendarBarBottom: CGFloat = 12
    /// The top toolbar's top edge: 12, as the bottom bar sits 12 from the bottom.
    static let calendarFrameTop: CGFloat = 12
    /// The toolbar's middle line, from the window top: the window buttons centre on it.
    static let calendarToolbarMidY: CGFloat = calendarFrameTop + pillHeight / 2
    /// Green button to the time pill (Safari's gap to its first toolbar control).
    static let calendarPillGap: CGFloat = 17
    /// Space the window buttons take (prototype: three 12pt dots, 8 apart). The Mac
    /// replaces it with the real buttons' width.
    static let calendarButtonsWidth: CGFloat = 52
    /// Scroll distance (pt) over which the header transitions opaque → glass.
    static let headerScrollFadeDistance: CGFloat = 48
    /// Pill sizes (Arjun, Dec 3 2026). Mac: 36, Safari's toolbar size, 14 text, 14 side
    /// padding. iPhone and iPad (touch): iA Writer's iPhone sizes, measured from his
    /// iPhone 16 Pro screenshot, because 36 was too small for fingers: 44 tall with 17
    /// text and 16 side padding. Every touch pill is 44, the bottom bar too (Arjun: one
    /// size, 44; iPad joined iPhone the same day).
    #if os(iOS)
    static let isPhone = UIDevice.current.userInterfaceIdiom == .phone
    static let isTouch = true
    #else
    static let isPhone = false
    static let isTouch = false
    #endif
    static let pillHeight: CGFloat = isTouch ? 44 : 36
    static let pillFontSize: CGFloat = isTouch ? 17 : 14
    static let pillPadding: CGFloat = isTouch ? 16 : 14
    /// Floating Liquid Glass control bar — search field height, glass fill, and insets.
    static let floatingSearchBarHeight: CGFloat = pillHeight
    /// Bottom control bar icon buttons — round pills on Mac and iPad.
    static let controlBarButtonSize: CGFloat = pillHeight
    /// iPhone and iPad: the same 44 pill, with iA Writer's 19pt symbols (measured glyphs: search 19, plus 16).
    static let compactControlBarHeight: CGFloat = pillHeight
    static let compactControlBarButtonSize: CGFloat = pillHeight
    static let compactControlBarSymbolSize: CGFloat = isTouch ? 19 : 16
    /// iPhone: gap between Dynamic Island / notch and the sticky header card.
    /// The top is the one edge that adds gutter + safe area (as on the web).
    static var compactHeaderBelowSafeAreaGap: CGFloat { windowInset }
    /// Reduced tint so Liquid Glass occlusion reads through the control cluster.
    static let controlBarGlassFillOpacity: CGFloat = 0.62
    static let controlBarSpacing: CGFloat = 8

    // MARK: Edge gaps (web `--gap-*`, PR #95)
    // One gap per side: the gutter, or the device's safe-area inset where that is
    // larger. Never both added together, so the bottom controls sit as far from the
    // screen edge as the header and grid sit from theirs.

    /// The gap for one edge: `max(gutter, safe-area inset)`.
    static func edgeGap(safeInset: CGFloat) -> CGFloat {
        max(windowInset, safeInset)
    }

    /// The window's real safe-area insets. Views that ignore the bottom safe area
    /// (so the grid scrolls under the home indicator) read 0 from their own
    /// GeometryProxy, which put the iPhone control bar under the screen edge.
    #if os(iOS)
    @MainActor static var windowSafeArea: UIEdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        return (windows.first(where: \.isKeyWindow) ?? windows.first)?.safeAreaInsets ?? .zero
    }
    #endif

    /// Bottom edge gap for the floating control bar and the side panel.
    @MainActor static func bottomEdgeGap(proxySafeBottom: CGFloat = 0) -> CGFloat {
        #if os(iOS)
        edgeGap(safeInset: max(proxySafeBottom, windowSafeArea.bottom))
        #else
        edgeGap(safeInset: proxySafeBottom)
        #endif
    }

    /// Control bar height for the current layout width.
    static func controlBarHeight(compactPhone: Bool) -> CGFloat {
        compactPhone ? compactControlBarHeight : floatingSearchBarHeight
    }
    static func controlBarButtonDiameter(compactPhone: Bool) -> CGFloat {
        compactPhone ? compactControlBarButtonSize : controlBarButtonSize
    }
    static func controlBarSymbolSize(compactPhone: Bool) -> CGFloat {
        compactPhone || isTouch ? compactControlBarSymbolSize : iconButtonSymbolSize   // iPad too (44 pills)
    }
    /// Scroll padding so the last grid cards clear the floating control bar:
    /// bar + its edge gap + one section gap.
    static func floatingSearchScrollInset(compactPhone: Bool, bottomGap: CGFloat) -> CGFloat {
        controlBarHeight(compactPhone: compactPhone) + bottomGap + sectionGap
    }
    /// Top scroll inset when the sticky header floats over the grid on iPhone.
    static func compactHeaderScrollInset(safeTop: CGFloat) -> CGFloat {
        safeTop + compactHeaderBelowSafeAreaGap + headerHeight + sectionGap
    }
    /// Top scroll inset when the header floats over the grid (header + gap + top inset).
    static var headerOverlayScrollInset: CGFloat {
        headerHeight + sectionGap + windowInset
    }
    /// Header / toolbar icon buttons — web `.header-btn` (32×32, 8pt radius).
    static let iconButtonFootprint: CGFloat = 32
    static let iconButtonCornerRadius: CGFloat = 8
    static let iconButtonSymbolSize: CGFloat = 16
}
