import SwiftUI
import VisionKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Live Text and subject lift-out over the detail view's picture (Dec 2 2026, Apple apps
/// only): select or copy words in the picture, look up what's in it, and drag or copy its
/// subject out, as in Photos. Sits exactly over the picture; the picture is read only
/// while the detail view shows it, and touches that miss text or a subject pass through.
struct LiveTextOverlay {
    /// The bitmap on screen.
    let image: CGImage
    /// Changes when the picture changes, so it is read again.
    let key: String

    @MainActor final class Reader {
        static let analyzer = ImageAnalyzer()
        var key: String?
        var task: Task<Void, Never>?

        /// Reads `image` once per key and hands the result to `show`.
        func read(_ image: CGImage, key: String, show: @escaping @MainActor (ImageAnalysis?) -> Void) {
            guard ImageAnalyzer.isSupported, key != self.key else { return }
            self.key = key
            task?.cancel()
            show(nil)
            task = Task { @MainActor in
                let config = ImageAnalyzer.Configuration([.text, .visualLookUp])
                let analysis = try? await Self.analyzer.analyze(image, orientation: .up, configuration: config)
                guard !Task.isCancelled else { return }
                show(analysis)
            }
        }
    }
}

#if os(macOS)
extension LiveTextOverlay: NSViewRepresentable {
    final class Coordinator: NSObject, ImageAnalysisOverlayViewDelegate {
        let reader = Reader()
        /// The overlay covers the whole picture.
        func contentsRect(for overlayView: ImageAnalysisOverlayView) -> CGRect { CGRect(x: 0, y: 0, width: 1, height: 1) }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    /// Holds the overlay and lets clicks that miss text or a subject reach the detail view.
    final class Holder: NSView {
        let overlay = ImageAnalysisOverlayView()
        override init(frame: NSRect) {
            super.init(frame: frame)
            overlay.autoresizingMask = [.width, .height]
            overlay.frame = bounds
            addSubview(overlay)
        }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: NSPoint) -> NSView? {
            let local = convert(point, from: superview)
            guard bounds.contains(local) else { return nil }
            let inOverlay = overlay.convert(local, from: self)
            guard overlay.hasActiveTextSelection || overlay.hasInteractiveItem(at: inOverlay) else { return nil }
            return super.hitTest(point)
        }
    }

    func makeNSView(context: Context) -> Holder {
        let view = Holder()
        view.overlay.delegate = context.coordinator
        view.overlay.preferredInteractionTypes = .automatic
        // No Live Text button: the picture stays as it was until someone points at text.
        view.overlay.isSupplementaryInterfaceHidden = true
        return view
    }

    func updateNSView(_ view: Holder, context: Context) {
        let overlay = view.overlay
        context.coordinator.reader.read(image, key: key) { overlay.analysis = $0 }
    }

    static func dismantleNSView(_ view: Holder, coordinator: Coordinator) {
        coordinator.reader.task?.cancel()
        view.overlay.analysis = nil
    }
}
#else
extension LiveTextOverlay: UIViewRepresentable {
    final class Coordinator: NSObject, ImageAnalysisInteractionDelegate {
        let reader = Reader()
        let interaction = ImageAnalysisInteraction()
        func contentsRect(for interaction: ImageAnalysisInteraction) -> CGRect { CGRect(x: 0, y: 0, width: 1, height: 1) }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    /// Lets touches that miss text or a subject reach the detail view.
    final class Holder: UIView {
        weak var interaction: ImageAnalysisInteraction?
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            guard let interaction, super.point(inside: point, with: event) else { return false }
            return interaction.hasActiveTextSelection || interaction.hasInteractiveItem(at: point)
        }
    }

    func makeUIView(context: Context) -> Holder {
        let view = Holder()
        view.backgroundColor = .clear
        let interaction = context.coordinator.interaction
        interaction.delegate = context.coordinator
        interaction.preferredInteractionTypes = .automatic
        // No Live Text button: the picture stays as it was until someone touches text.
        interaction.isSupplementaryInterfaceHidden = true
        view.addInteraction(interaction)
        view.interaction = interaction
        return view
    }

    func updateUIView(_ view: Holder, context: Context) {
        let interaction = context.coordinator.interaction
        context.coordinator.reader.read(image, key: key) { interaction.analysis = $0 }
    }

    static func dismantleUIView(_ view: Holder, coordinator: Coordinator) {
        coordinator.reader.task?.cancel()
        coordinator.interaction.analysis = nil
    }
}
#endif
