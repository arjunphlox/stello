import SwiftUI
import SwiftData

#if os(macOS)
import AppKit
#else
import UIKit
#endif

@main
struct StelloApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(StelloAppDelegate.self) private var appDelegate
    #else
    @UIApplicationDelegateAdaptor(StelloAppDelegate.self) private var appDelegate
    #endif

    let container: ModelContainer

    init() {
        _ = LaunchClock.start
        StelloFont.registerBundledKarstFonts()
        Self.applyScreenshotLaunchFixtures()

        // Screenshot runs use a clean in-memory store so CloudKit-synced legacy records
        // (stale titles / duplicates) don't pollute the captured grid.
        // Unit tests are hosted by the app: never let a test run open the real iCloud library.
        #if DEBUG
        // The 10k scale check needs a store that keeps image bytes on disk like the real
        // library; an in-memory store holds every cover in RAM and swamps the budget.
        if ScaleCheck.isEnabled {
            container = try! StelloStore.makeScaleCheckContainer()
            StelloStore.live = container
            return
        }
        #endif
        if ProcessInfo.processInfo.arguments.contains("-screenshotCleanStore")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            container = try! StelloStore.makeInMemoryContainer()
            StelloStore.live = container
            return
        }
        do {
            container = try StelloStore.makeContainer()
        } catch {
            // App Group container unavailable (e.g. entitlement not yet provisioned);
            // fall back to local store so the app still launches.
            print("⚠️ App Group container failed (\(error)); falling back to local store")
            container = try! StelloStore.makeLocalContainer()
        }
        StelloStore.live = container
        LaunchClock.mark("store")
        SeedData.prepareSyncedStore(in: container.mainContext)
        LaunchClock.mark("dedupe")
        _ = SyncChildTracking.install
        _ = CoverImageCache.watchMemoryPressure
    }

    var body: some Scene {
        WindowGroup {
            RootView(container: container)
                // Links and files go to the window that's open (Dec 6 2026: on the Mac a widget
                // link opened a second window behind, and the one on screen did nothing).
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        }
        .handlesExternalEvents(matching: ["*"])
        #if os(macOS)
        .defaultSize(width: 1200, height: 800)
        #endif
    }

    private static func applyScreenshotLaunchFixtures() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-screenshotAccentsDark") {
            UserDefaults.standard.set(ColorMode.dark.rawValue, forKey: ThemeAppearancePreference.storageKey)
        } else if args.contains("-screenshotAccentsLight") {
            UserDefaults.standard.set(ColorMode.light.rawValue, forKey: ThemeAppearancePreference.storageKey)
        }
        if args.contains("-screenshotUserPrefs") {
            UserDefaults.standard.set("Arjun", forKey: "profile.name")
            UserDefaults.standard.set("Designer", forKey: "profile.designation")
        }
        if args.contains("-screenshotPanelHalf") {
            UserDefaults.standard.set(0.5, forKey: "panel.widthFraction")
        }
    }
}

/// Resolves stored appearance preference (`system` / `light` / `dark`) against the device scheme.
private struct RootView: View {
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @AppStorage(ThemeAppearancePreference.storageKey) private var rawMode: String = ThemeAppearancePreference.defaultMode
    @AppStorage("theme.accent") private var rawAccent: String = AccentColor.amber.rawValue

    let container: ModelContainer
    private let enrichmentCoordinator = EnrichmentCoordinator()
    @State private var libraryWindow: LibraryWindow

    init(container: ModelContainer) {
        self.container = container
        _libraryWindow = State(initialValue: LibraryWindow.atLaunch(in: container.mainContext))
    }

    private var theme: AppTheme {
        let mode = ThemeAppearancePreference.resolvedColorMode(rawMode: rawMode, systemScheme: systemScheme)
        let accent = AccentColor.resolved(storedRawValue: rawAccent, for: mode)
        return AppTheme(mode: mode, accent: accent)
    }

    var body: some View {
        ContentView(libraryLimit: libraryWindow.limit)
            .environment(libraryWindow)
            .modelContainer(container)
            .environment(\.appTheme, theme)
            .environment(\.enrichmentCoordinator, enrichmentCoordinator)
            .environment(UserProfileStore.shared)
            .preferredColorScheme(ThemeAppearancePreference.preferredColorScheme(rawMode: rawMode, theme: theme))
            .onAppear { LaunchClock.mark("first_view") }
            .onOpenURL { url in
                // stello:// links come from the widgets; anything else is a file to import.
                if WidgetLinks.shared.handle(url) { return }
                DropImportService.importFileURL(url, context: context, coordinator: enrichmentCoordinator)
            }
            // Keep the Home Screen / desktop widgets' cache in step with the library.
            .task { WidgetCacheWriter.shared.start(container: container) }
            // Apply saves/edits made in the web app (iCloud inbox).
            .task {
                WebInboxProcessor.shared.start(context: container.mainContext, coordinator: enrichmentCoordinator)
            }
            // Keep the web copy (Stello account) in step with this library.
            .task { SyncBridge.shared.start(container: container) }
            // Write saves, edits and deletes to the folders in Settings › Folders.
            .task { FolderWriteObserver.shared.start(container: container) }
            // Safari extension test: let Stello in Safari read the folders through this app.
            .task { SafariBridge.start() }
            // Saves from Safari (menu, drop shelf, popup) and the share sheet's canvas row.
            .task { SafariInbox.shared.start(context: container.mainContext, coordinator: enrichmentCoordinator) }
            // Re-read the folders in Settings › Folders (changed files only).
            .task { FolderSources.shared.refreshAll() }
            // Canvases and saved views are files in the folder: read them again.
            .task { await CanvasStore.shared.syncWithFolder() }
            // Mac, once: put the canvases and items only the old copies hold into the folder.
            .task { await FolderMoveIn.runOnce(container: container) }
            #if os(macOS)
            // On the Mac, switching back from Finder or an editor doesn't change scenePhase:
            // read the folders again when Stello comes to the front, and every minute while
            // it's in front, so edits made in the files show up.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                FolderSources.shared.refreshAll()
                Task { await CanvasStore.shared.syncWithFolder() }
            }
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    if NSApp.isActive { FolderSources.shared.refreshAll() }
                }
            }
            #endif
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    FolderSources.shared.refreshAll()
                    Task { await CanvasStore.shared.syncWithFolder() }
                    SafariBridge.publishBookmarks()
                    FolderWriteObserver.shared.poke()
                    SafariInbox.shared.processSoon()
                    Task { await WebInboxProcessor.shared.processPending() }
                    Task { await SyncBridge.shared.sync() }
                }
                if phase == .background { WidgetCacheWriter.shared.flush() }
                #if os(iOS)
                if phase == .background { SyncBridge.scheduleBackgroundRefresh() }
                #endif
            }
    }
}

// MARK: - Remote notifications (web inbox pushes)

/// Registers for CloudKit silent pushes and hands inbox pushes to
/// `WebInboxProcessor`, so web saves are processed without opening the app.
#if os(macOS)
final class StelloAppDelegate: NSObject, NSApplicationDelegate {
    /// Read before launch finishes, while the launch event is still the current one.
    private var openedAtLogin = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        openedAtLogin = LoginLaunch.launchedAtLogin
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Stello Dev has no iCloud, so no CloudKit pushes to ask for.
        if !AppIdentity.isDev { NSApplication.shared.registerForRemoteNotifications() }
        // The menu bar drop icon. Opened at login, Stello stays hidden behind it.
        MenuBarDropZone.shared.install()
        if openedAtLogin { NSApp.hide(nil) }
    }

    /// Continuity Camera ("Import from iPhone" in the menu bar icon's menu) asks the app,
    /// through its delegate, who takes the picture.
    @objc func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                              returnType: NSPasteboard.PasteboardType?) -> Any? {
        MenuBarDropZone.shared.requestor(sendType: sendType, returnType: returnType)
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        guard WebInboxProcessor.isInboxNotification(userInfo) else { return }
        Task { @MainActor in await WebInboxProcessor.shared.processPending() }
    }
}
#else
final class StelloAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if !AppIdentity.isDev { application.registerForRemoteNotifications() }
        if !SyncBridge.isDisabled { SyncBridge.registerBackgroundRefresh() }
        return true
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any]
    ) async -> UIBackgroundFetchResult {
        guard WebInboxProcessor.isInboxNotification(userInfo) else { return .noData }
        await WebInboxProcessor.shared.processPending()
        return .newData
    }
}
#endif
