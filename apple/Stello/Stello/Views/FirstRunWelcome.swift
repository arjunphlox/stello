import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// First run (TestFlight readiness, Dec 3 2026): no folder added yet. A folder is required,
/// so the whole window is one Stello card (Arjun: full screen, card style, nothing else to
/// tap while there are no items) that makes "Stello Library" in iCloud Drive with Apple's
/// own sheet, filled in (two taps). Anything saved before the folder exists (share sheet,
/// Shortcuts) is owed a file (`FolderSources.pendingWrites`), written right after.
/// On a second device, when the shared list already names a folder, the card offers
/// "Allow access" to it instead.
struct FirstRunWelcome: View {
    @Environment(\.appTheme) private var theme
    @State private var sources = FolderSources.shared
    @State private var picking = false
    @State private var message: String?

    static let folderName = "Stello Library"

    private var waiting: FolderSources.SharedFolder? { sources.sharedAwaitingAccess.first }
    private var buttonHeight: CGFloat { StelloLayout.isPhone ? 44 : 36 }

    #if os(macOS)
    private let inset = StelloLayout.calendarFrameInset
    private let radius = StelloLayout.calendarFrameRadius
    /// As on the Cover: the window buttons sit in the top bar's row, the card starts below it.
    private let top = StelloLayout.calendarFrameTop + StelloLayout.pillHeight + StelloLayout.calendarFrameInset
    #else
    private let inset = TimeGridView.inset
    private let radius = TimeGridView.radius
    private let top = TimeGridView.inset
    #endif

    /// The Cover's Stello card (TimeGridView `drawStelloTitle`), filling the window: accent
    /// fill, "Stello" in its card units at the bottom left, a tagline at the bottom right.
    /// The welcome's words and buttons sit at the top left, in the card's ink.
    var body: some View {
        GeometryReader { geo in
            let card = CGSize(width: max(0, geo.size.width - 2 * inset), height: max(0, geo.size.height - top - inset))
            // Card units, as on the Cover: 200 across the longer side, title 11, padding 4.
            let u = max(card.width, card.height) / 200
            let pad = max(20, 4 * u)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(theme.accentColor)
                ScrollView {
                    welcome
                        .frame(maxWidth: 440, alignment: .leading)
                        .padding(.horizontal, pad)
                        .padding(.top, pad)
                        .padding(.bottom, 11 * u + 2 * pad)   // clear of the Stello title
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                VStack {
                    Spacer()
                    HStack(alignment: .lastTextBaseline) {
                        Text("Stello")
                            .font(.karst(size: 11 * u))
                            .tracking(-0.03 * 11 * u)
                            .foregroundStyle(ink)
                        Spacer(minLength: 12)
                        if 11 * u >= 30 {
                            Text("Saved, not forgotten")
                                .font(.karst(size: max(11, 3 * u)))
                                .foregroundStyle(ink.opacity(0.55))
                        }
                    }
                    .padding(.horizontal, pad)
                    .padding(.bottom, max(12, 3 * u))
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .frame(width: card.width, height: card.height)
            .offset(x: inset, y: top)
        }
        .background(theme.background.ignoresSafeArea())
        #if os(macOS)
        // The app's own window chrome: no title bar, the window buttons in the card's corner.
        .ignoresSafeArea(edges: .top)
        .background(MacWindowConfigurator())
        .onAppear { WindowChromeController.shared.calendarChrome = true }
        #endif
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            finish(url)
        }
        #if os(macOS)
        .fileDialogDefaultDirectory(waiting.map { Self.iCloudDrive.appendingPathComponent(String($0.place.dropFirst("iCloud Drive/".count))) } ?? Self.iCloudDrive)
        #endif
    }

    private var ink: Color { theme.accentContrast }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(waiting == nil ? "Make your Stello Library" : "Your library is in iCloud Drive")
                .font(.karst(size: StelloLayout.isPhone ? 28 : 32, weight: .medium))
                .tracking(-0.4)
                .foregroundStyle(ink)
                .padding(.bottom, 10)
            Text(waiting.map { "Your other device keeps it in \($0.place). Let this \(Self.deviceName) open it too." }
                 ?? "Stello keeps every save as a file in one folder you own. Make it in iCloud Drive and your Mac, iPad and iPhone share it.")
                .font(.karst(size: StelloLayout.isPhone ? 17 : 15))
                .foregroundStyle(ink.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 20)

            Button(waiting == nil ? "Make “\(Self.folderName)”" : "Allow access") {
                if waiting == nil { make() } else { picking = true }
            }
            .buttonStyle(WelcomeButtonStyle(height: buttonHeight, filled: true))

            Button(waiting == nil ? "Use a folder I already have…" : "Make a new one instead") {
                if waiting == nil { picking = true } else { make() }
            }
            .buttonStyle(WelcomeButtonStyle(height: buttonHeight, filled: false))
            .padding(.top, 8)

            if let message {
                Text(message)
                    .font(.karst(.callout))
                    .foregroundStyle(ink.opacity(0.75))
                    .padding(.top, 12)
            } else if sources.unsavedCount > 0 {
                let n = sources.unsavedCount
                Text("\(n) save\(n == 1 ? " is" : "s are") waiting. They go in as soon as the folder is made.")
                    .font(.karst(.callout))
                    .foregroundStyle(ink.opacity(0.75))
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: 360, alignment: .leading)
    }

    private static var deviceName: String {
        #if os(macOS)
        return "Mac"
        #else
        return UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        #endif
    }

    /// Adds the folder, then writes the saves made before it existed.
    @discardableResult
    private func finish(_ url: URL) -> Bool {
        let outcome = sources.add(url: url)
        switch outcome {
        case .added:
            message = nil
            FolderWriteObserver.shared.poke()
        case .duplicate(let name): message = "\(name) is already added."
        case .covered(let name): message = "Already covered by \(name)."
        case .covers(let name): message = "That folder holds \(name), which is already added."
        case .failed: message = "Couldn’t open that folder. Try “Use a folder I already have”."
        }
        if case .added = outcome { return true }
        return false
    }

    // MARK: - Making the folder

    #if os(macOS)
    /// iCloud Drive in the real home (the app's own home is its sandbox container).
    static var iCloudDrive: URL {
        var home = NSHomeDirectory()
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir { home = String(cString: dir) }
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }

    /// A save sheet already set to "Stello Library" in iCloud Drive: one more click makes it.
    /// A folder of that name that already exists is used as it is, never replaced.
    private func make() {
        let panel = NSSavePanel()
        panel.title = "Make your Stello Library"
        panel.message = "Stello keeps every save here as a file."
        panel.prompt = "Create"
        panel.nameFieldLabel = "Name:"
        panel.nameFieldStringValue = Self.folderName
        panel.directoryURL = Self.iCloudDrive
        panel.canCreateDirectories = true
        panel.isExtensionHidden = true
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                } catch {
                    message = "Couldn’t make the folder there. Try another place."
                    return
                }
                finish(url)
            }
        }
    }
    #else
    /// The Files sheet, exporting an empty "Stello Library" folder: pick iCloud Drive (it
    /// opens there) and tap Move. If the folder Files returns can't be kept, the folder
    /// picker opens on it so one tap gives Stello access.
    private func make() {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("first-run-\(UUID().uuidString)", isDirectory: true)
        let folder = staging.appendingPathComponent(Self.folderName, isDirectory: true)
        do { try fm.createDirectory(at: folder, withIntermediateDirectories: true) } catch {
            picking = true
            return
        }
        FolderExportPresenter.shared.present(folder) { url in
            try? fm.removeItem(at: staging)
            guard let url else { return }
            _ = url.startAccessingSecurityScopedResource()
            // Files couldn't hand over a folder Stello can keep: pick it once in the folder picker.
            if !finish(url), sources.folders.isEmpty { message = nil; picking = true }
        }
    }
    #endif
}

#if !os(macOS)
/// Presents the Files export sheet from SwiftUI and hands back where the folder went.
@MainActor
final class FolderExportPresenter: NSObject, UIDocumentPickerDelegate {
    static let shared = FolderExportPresenter()
    private var done: ((URL?) -> Void)?

    func present(_ folder: URL, done: @escaping (URL?) -> Void) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var top = scene?.windows.first(where: \.isKeyWindow)?.rootViewController else { done(nil); return }
        while let next = top.presentedViewController { top = next }
        let picker = UIDocumentPickerViewController(forExporting: [folder], asCopy: false)
        picker.delegate = self
        self.done = done
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        done?(urls.first); done = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        done?(nil); done = nil
    }
}
#endif

private struct WelcomeButtonStyle: ButtonStyle {
    @Environment(\.appTheme) private var theme
    let height: CGFloat
    let filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        let ink = theme.accentContrast
        configuration.label
            .font(.karst(size: StelloLayout.isPhone ? 17 : 14, weight: .medium))
            .foregroundStyle(filled ? theme.accentColor : ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(filled ? ink : .clear, in: Capsule())
            .overlay { if !filled { Capsule().stroke(ink.opacity(0.35), lineWidth: 1) } }
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
