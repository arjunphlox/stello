#if os(macOS)
import AppKit
import SwiftUI

/// Transparent native title bar with traffic lights inset inside the header card (12pt).
/// Re-applies positioning on layout, resize, and fullscreen transitions.
struct MacWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowChromeHostView {
        let view = WindowChromeHostView()
        view.onWindowChange = { window in
            WindowChromeController.shared.attach(to: window)
        }
        return view
    }

    func updateNSView(_ nsView: WindowChromeHostView, context: Context) {
        if let window = nsView.window {
            WindowChromeController.shared.attach(to: window)
        }
    }
}

/// Configures window chrome and keeps traffic lights inset within the header card.
final class WindowChromeController {
    static let shared = WindowChromeController()

    private weak var window: NSWindow?
    private var observers: [NSObjectProtocol] = []
    /// The buttons' size and gap, read once from AppKit's own first layout. Re-reading them
    /// each time let a later AppKit re-layout (Dec 3 2026: in the detail view) change the
    /// width the pills start after, so the buttons and the top bar shifted.
    private var metrics: (size: NSSize, spacing: CGFloat)?
    /// Guards against re-entering while the buttons are being moved.
    private var placing = false
    private weak var watchedButton: NSView?

    /// The calendar is on screen: the buttons sit on its frame line, in the gap
    /// before the time pill (prototype option 2), instead of inside the header card.
    var calendarChrome = false {
        didSet { if oldValue != calendarChrome, let window { repositionTrafficLights(in: window) } }
    }
    /// Width of the three buttons, close to zoom (the calendar places its pill after them).
    private(set) var buttonsWidth: CGFloat = SenapsoLayout.calendarButtonsWidth

    func attach(to window: NSWindow) {
        configureWindow(window)
        if self.window !== window {
            detachObservers()
            self.window = window
            installObservers(for: window)
        }
        repositionTrafficLights(in: window)
    }

    func repositionTrafficLights(in window: NSWindow) {
        guard let close = window.standardWindowButton(.closeButton),
              let mini = window.standardWindowButton(.miniaturizeButton),
              let zoom = window.standardWindowButton(.zoomButton),
              let titlebarContainer = close.superview else { return }

        guard !placing else { return }
        placing = true
        defer { placing = false }

        for button in [close, mini, zoom] {
            button.isHidden = false
            // the detail view fades the buttons with its controls (TimeGridView); keep its fade
            if !DetailViewState.shared.chromeHidden { button.alphaValue = 1 }
        }

        if metrics == nil {
            metrics = (close.frame.size, max(0, mini.frame.origin.x - close.frame.origin.x - close.frame.width))
        }
        let buttonSize = metrics!.size
        let spacing = metrics!.spacing
        buttonsWidth = 3 * buttonSize.width + 2 * spacing
        watch(close)
        let y: CGFloat
        var x: CGFloat
        if calendarChrome {
            // Centred on the calendar's top toolbar, one inset from the left.
            x = SenapsoLayout.calendarButtonsX
            y = titlebarContainer.frame.height - SenapsoLayout.calendarToolbarMidY - buttonSize.height / 2
        } else {
            // Window inset reaches the header card edge; header padding is the 12pt gap inside the card.
            let inset = SenapsoLayout.windowInset + SenapsoLayout.headerPadding
            y = titlebarContainer.frame.height - inset - buttonSize.height
            x = inset
        }

        for button in [close, mini, zoom] {
            button.setFrameOrigin(NSPoint(x: x, y: y))
            x += buttonSize.width + spacing
        }
    }

    /// AppKit sometimes lays the buttons out again on its own (title bar changes); put them
    /// back as soon as the close button moves.
    private func watch(_ button: NSView) {
        guard watchedButton !== button else { return }
        watchedButton = button
        button.postsFrameChangedNotifications = true
        let observer = NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: button, queue: .main) { [weak self] _ in
            guard let self, let window = self.window else { return }
            self.repositionTrafficLights(in: window)
        }
        observers.append(observer)
    }

    private func configureWindow(_ window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.backgroundColor = NSColor.clear
        window.isOpaque = false
        if #available(macOS 15.0, *) {
            window.titlebarSeparatorStyle = .none
        }
        if #available(macOS 11.0, *) {
            window.toolbar?.displayMode = .iconOnly
        }
    }

    private func installObservers(for window: NSWindow) {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didResizeNotification,
            NSWindow.didEnterFullScreenNotification,
            NSWindow.didExitFullScreenNotification,
            NSWindow.didBecomeKeyNotification,
            NSWindow.didChangeScreenNotification,
        ]
        for name in names {
            let observer = center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                guard let window = self?.window else { return }
                self?.repositionTrafficLights(in: window)
            }
            observers.append(observer)
        }
    }

    private func detachObservers() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        watchedButton = nil
    }
}

/// Notifies when attached to a window so title-bar chrome is configured after mount.
final class WindowChromeHostView: NSView {
    var onWindowChange: ((NSWindow) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            DispatchQueue.main.async { [weak self] in
                guard let window = self?.window else { return }
                self?.onWindowChange?(window)
            }
        }
    }

    override func layout() {
        super.layout()
        if let window {
            WindowChromeController.shared.repositionTrafficLights(in: window)
        }
    }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        if let window {
            WindowChromeController.shared.repositionTrafficLights(in: window)
        }
    }
}
#endif
