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

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            ScrollView {
                card
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 32)
                    .frame(maxWidth: .infinity)
                    .containerRelativeFrame(.vertical, alignment: .center) { h, _ in h }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            finish(url)
        }
        #if os(macOS)
        .fileDialogDefaultDirectory(waiting.map { Self.iCloudDrive.appendingPathComponent(String($0.place.dropFirst("iCloud Drive/".count))) } ?? Self.iCloudDrive)
        #endif
    }

    /// One Stello card: the imageless cover (neutral surface, glyph, title on the dark top
    /// fade, place pill bottom right), then the words and the two buttons.
    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            cover
            VStack(alignment: .leading, spacing: 0) {
                Text(waiting.map { "Your other device keeps your library in \($0.place). Let this \(Self.deviceName) open it too." }
                     ?? "Stello keeps every save as a file in one folder you own. Make it in iCloud Drive and your Mac, iPad and iPhone share it.")
                    .font(.karst(.body))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)

                Button(waiting == nil ? "Make “\(Self.folderName)”" : "Allow access") {
                    if waiting == nil { make() } else { picking = true }
                }
                .buttonStyle(WelcomeButtonStyle(height: buttonHeight, filled: true))

                Button(waiting == nil ? "Use a folder I already have…" : "Make a new one instead") {
                    if waiting == nil { picking = true } else { make() }
                }
                .buttonStyle(WelcomeButtonStyle(height: buttonHeight, filled: false))
                .padding(.top, 6)

                if let message {
                    Text(message)
                        .font(.karst(.callout))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.top, 10)
                } else if sources.unsavedCount > 0 {
                    let n = sources.unsavedCount
                    Label("\(n) save\(n == 1 ? " is" : "s are") waiting. They go in as soon as the folder is made.",
                          systemImage: "circle.fill")
                        .labelStyle(WaitingLabelStyle(dot: theme.accentColor))
                        .font(.karst(.callout))
                        .foregroundStyle(theme.textSecondary)
                        .padding(.top, 10)
                }
            }
            .padding(16)
        }
        .background(theme.backgroundSubtle)
        .clipShape(RoundedRectangle(cornerRadius: Self.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Self.cardRadius, style: .continuous).stroke(theme.borderSubtle, lineWidth: 1))
    }

    /// The item card's imageless cover (`ItemCardView.glyphSurface` + title fade + pill).
    private var cover: some View {
        ZStack {
            theme.mode == .light ? theme.borderSubtle : theme.surfaceRaised
            Image(systemName: "folder")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(theme.textDim)
        }
        .frame(maxWidth: .infinity)
        .frame(height: StelloLayout.isPhone ? 200 : 240)
        .overlay(alignment: .top) {
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [.black.opacity(0.82), .black.opacity(0.45), .black.opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 110)
                VStack(alignment: .leading, spacing: 4) {
                    Text(waiting == nil ? "Make your Stello Library" : "Your library is in iCloud Drive")
                        .font(.karst(.title, weight: .medium))
                        .foregroundStyle(Color(white: 0.93))
                    Text("Welcome to Stello")
                        .font(.karst(.footnote, weight: .medium))
                        .foregroundStyle(Color(white: 0.93).opacity(0.65))
                }
                .shadow(color: .black.opacity(0.4), radius: 2)
                .padding(14)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
        }
        .overlay(alignment: .bottomTrailing) {
            Text(waiting?.place ?? "iCloud Drive/\(Self.folderName)")
                .font(.karst(size: 12, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.22))
                .background { Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark) }
                .foregroundStyle(.white)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 0.5))
                .padding(10)
        }
    }

    private static let cardRadius: CGFloat = 4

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
        configuration.label
            .font(.karst(size: StelloLayout.isPhone ? 17 : 14, weight: .medium))
            .foregroundStyle(filled ? theme.accentContrast : theme.accentColor)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(filled ? theme.accentColor : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

private struct WaitingLabelStyle: LabelStyle {
    let dot: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(dot).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            configuration.title
        }
    }
}
