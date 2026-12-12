import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// How Senapso feels under the fingers: one stretch rule and a few taps, shared by every
/// gesture so the canvas, the panel and the detail view all push back the same way.
/// Web twin: feel.js (no haptics there; Safari can't vibrate).
enum Feel {
    // MARK: Stretch (rubber-banding)

    /// How far something shows when pulled `over` points past its limit, inside a space
    /// `span` points across (iOS's scroll-view curve). Starts at about half the pull and
    /// never reaches `span`.
    static func rubber(_ over: CGFloat, span: CGFloat) -> CGFloat {
        guard span > 0, over != 0 else { return 0 }
        let a = abs(over), c: CGFloat = 0.55
        let shown = (1 - 1 / (a * c / span + 1)) * span
        return over < 0 ? -shown : shown
    }

    /// A value kept between `lo` and `hi`, stretching past either end instead of stopping.
    static func rubber(_ v: CGFloat, lo: CGFloat, hi: CGFloat, span: CGFloat) -> CGFloat {
        if v < lo { return lo + rubber(v - lo, span: span) }
        if v > hi { return hi + rubber(v - hi, span: span) }
        return v
    }

    /// Zoom stretches in steps of scale (log), so it feels the same at both ends.
    static func rubberScale(_ k: CGFloat, lo: CGFloat, hi: CGFloat) -> CGFloat {
        guard k > 0, lo > 0, hi > 0 else { return k }
        if k < lo { return lo * exp(rubber(log(k / lo), span: 0.5)) }
        if k > hi { return hi * exp(rubber(log(k / hi), span: 0.5)) }
        return k
    }

    /// How long the spring back takes.
    static let springBack: Double = 0.38

    // MARK: Haptics (Mac trackpad, iPad, iPhone)

    enum Kind {
        /// Hit an edge or a limit (once per push).
        case edge
        /// A choice changed: Arrange, a jump in the menu, a card added to a selection,
        /// a group box that appears under a dragged card.
        case tick
        /// A card picked up, or a long press that selects.
        case lift
        /// A card let go on the canvas.
        case drop
    }

    #if os(iOS)
    // Kept and prepared, so a tap lands on time and at full strength; a generator made at
    // the moment it fires can arrive late and faint (Arjun, Dec 3 2026: "very subtle").
    @MainActor private static let tickGen = UIImpactFeedbackGenerator(style: .light)
    @MainActor private static let edgeGen = UIImpactFeedbackGenerator(style: .rigid)
    @MainActor private static let liftGen = UIImpactFeedbackGenerator(style: .heavy)
    @MainActor private static let dropGen = UIImpactFeedbackGenerator(style: .medium)
    #endif

    /// Wakes the haptic engine as a gesture starts, so its first tap isn't late.
    @MainActor static func warm() {
        #if os(iOS)
        tickGen.prepare(); edgeGen.prepare()
        #endif
    }

    @MainActor static func tap(_ kind: Kind) {
        #if os(macOS)
        // Only a Force Touch trackpad with a finger on it feels this; mice ignore it.
        let p: NSHapticFeedbackManager.FeedbackPattern
        switch kind {
        case .edge: p = .levelChange
        case .tick: p = .alignment
        case .lift, .drop: p = .generic
        }
        NSHapticFeedbackManager.defaultPerformer.perform(p, performanceTime: .now)
        #else
        // iPhone only: iPads have no haptic motor.
        let g: UIImpactFeedbackGenerator
        switch kind {
        case .tick: g = tickGen
        case .edge: g = edgeGen
        case .lift: g = liftGen
        case .drop: g = dropGen
        }
        g.impactOccurred(intensity: 1)
        g.prepare()   // ready for the next one
        #endif
    }
}
