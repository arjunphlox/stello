import Foundation
import SwiftData

enum SenapsoStore {
    static let appGroupID = AppIdentity.appGroup
    static let cloudKitContainerID = AppIdentity.cloudKitContainer
    /// Senapso Dev keeps its library on this device only: no CloudKit (see AppIdentity).
    private static var cloudKit: ModelConfiguration.CloudKitDatabase {
        AppIdentity.isDev ? .none : .private(cloudKitContainerID)
    }

    /// The app's own container, set at launch, for work that runs without a window
    /// (App Intents: Shortcuts, Siri, Spotlight).
    nonisolated(unsafe) static var live: ModelContainer?

    /// Item IDs already counted as opened this app session (in-memory debounce).
    private(set) static var openedItemIDsThisSession = Set<UUID>()

    /// Records a detail-surface open for revisit tracking. Debounced per item per session.
    /// Does not mutate `updatedAt` — opens are activity, not content edits.
    static func recordOpen(for item: Item) {
        guard openedItemIDsThisSession.insert(item.id).inserted else { return }
        item.openCount += 1
        item.lastOpenedAt = .now
    }

    /// Clears session debounce — tests simulating a fresh app launch.
    static func resetRevisitSession() {
        openedItemIDsThisSession.removeAll()
    }

    /// Keeps `Item.coverAspect` right for every writer, in one place: on save, any item
    /// whose images changed gets its value recomputed. Rows that arrive through CloudKit
    /// carry the value with them.
    private static let coverAspectTracking: Void = {
        NotificationCenter.default.addObserver(
            forName: ModelContext.willSave, object: nil, queue: nil
        ) { notification in
            guard Thread.isMainThread, let context = notification.object as? ModelContext else { return }
            nonisolated(unsafe) let saving = context
            MainActor.assumeIsolated { refreshCoverAspects(in: saving) }
        }
    }()

    private static func refreshCoverAspects(in context: ModelContext) {
        var touched: [PersistentIdentifier: Item] = [:]
        for model in context.insertedModelsArray + context.changedModelsArray {
            if let item = model as? Item {
                touched[item.persistentModelID] = item
            } else if let image = model as? ItemImage, let item = image.item {
                touched[item.persistentModelID] = item
            }
        }
        for item in touched.values { item.refreshCoverAspect() }
    }

    /// Main app container — App Group SQLite with CloudKit sync.
    static func makeContainer() throws -> ModelContainer {
        _ = coverAspectTracking
        let schema = Schema([Item.self, ItemImage.self, Snippet.self, LocalAttachment.self])
        let config = ModelConfiguration(
            schema: schema,
            groupContainer: .identifier(appGroupID),
            cloudKitDatabase: cloudKit
        )
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// Share Extension container — same App Group SQLite, no CloudKit in the extension.
    /// The main app picks up new records and syncs them to CloudKit on next launch.
    static func makeExtensionContainer() throws -> ModelContainer {
        _ = coverAspectTracking
        let schema = Schema([Item.self, ItemImage.self, Snippet.self, LocalAttachment.self])
        let config = ModelConfiguration(
            schema: schema,
            groupContainer: .identifier(appGroupID),
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// Local container fallback — App Group path unavailable (e.g. entitlement not yet provisioned).
    static func makeLocalContainer() throws -> ModelContainer {
        _ = coverAspectTracking
        let schema = Schema([Item.self, ItemImage.self, Snippet.self, LocalAttachment.self])
        let config = ModelConfiguration(schema: schema, cloudKitDatabase: cloudKit)
        return try ModelContainer(for: schema, configurations: [config])
    }

    #if DEBUG
    /// Throwaway on-disk store for the 10k scale check: a fresh file in the temp folder
    /// each run, no App Group, no CloudKit. On disk so cover bytes sit in external
    /// storage like the real library, not in RAM.
    /// Set once the scale store is open; `ScaleCheck` refuses to seed anything else.
    static private(set) var scaleCheckStoreActive = false

    static func makeScaleCheckContainer() throws -> ModelContainer {
        _ = coverAspectTracking
        let folder = FileManager.default.temporaryDirectory.appending(path: "SenapsoScaleCheck", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let schema = Schema([Item.self, ItemImage.self, Snippet.self, LocalAttachment.self])
        let config = ModelConfiguration(schema: schema, url: folder.appending(path: "scale.store"), cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        scaleCheckStoreActive = true
        return container
    }
    #endif

    /// In-memory container for unit tests — no App Group, no CloudKit.
    static func makeInMemoryContainer() throws -> ModelContainer {
        _ = coverAspectTracking
        let schema = Schema([Item.self, ItemImage.self, Snippet.self, LocalAttachment.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [config])
    }
}
