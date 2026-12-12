import Foundation
import SwiftData
#if os(macOS)
import CoreGraphics
#else
import UIKit
#endif

/// When the long background passes (cover colours and words, AI summaries) may run on
/// this device (Dec 2 2026). On iPhone they ran all the time the app was open, 1 item a
/// second, with the main thread reading each cover and the on-device model warming the
/// phone, while the Mac does the same work and iCloud brings its results over anyway.
/// So the iPhone only does it while charging; any iPhone or iPad holds off in Low Power
/// Mode or when hot. The Mac always may. What you save or open is still handled at once.
@MainActor
enum BackgroundBudget {
    static var allowsLongWork: Bool {
        #if os(macOS)
        return true
        #else
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return true }
        let info = ProcessInfo.processInfo
        if info.isLowPowerModeEnabled { return false }
        if info.thermalState == .serious || info.thermalState == .critical { return false }
        guard UIDevice.current.userInterfaceIdiom == .phone else { return true }
        let device = UIDevice.current
        if !device.isBatteryMonitoringEnabled { device.isBatteryMonitoringEnabled = true }
        switch device.batteryState {
        case .charging, .full: return true
        case .unknown: return true   // the simulator
        default: return false
        }
        #endif
    }
}

/// The background pass that reads every item's cover once with `ImageInsights` (Dec 1
/// 2026, Apple apps only). Never part of an import or a save: it starts after launch,
/// works newest first, rests between items while someone is using the app, and keeps its
/// queue on the items (`imageInsightsVersion`), so it can stop anywhere.
@MainActor
enum ImageInsightsPass {
    private static var isRunning = false

    /// Saves go out in batches: each save makes the grid re-read the library on the main
    /// thread, so one per item would keep the app busy (same reason as the summary pass).
    static let saveBatchSize = 200
    static let saveBatchInterval: Duration = .seconds(120)
    /// How often an idle pass looks for new items (captures, imports, synced saves).
    static let idleCheck: Duration = .seconds(60)

    /// Runs until cancelled. Safe to call more than once: a second call returns at once.
    static func run(container: ModelContainer) async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        let context = ModelContext(container)
        context.autosaveEnabled = false
        while !Task.isCancelled {
            guard BackgroundBudget.allowsLongWork else {
                try? await Task.sleep(for: idleCheck)
                continue
            }
            let worked = await drain(context: context)
            if !worked { try? await Task.sleep(for: idleCheck) }
        }
    }

    /// Reads every item still waiting. True when it handled any.
    ///
    /// The waiting list is fetched once (the version loaded only), so each item costs one lookup on the
    /// main thread (fetching items again per step grew with the library: ~7,800 items made
    /// the iPhone crawl, Dec 2 2026). Decoding and Vision run off the main thread.
    static func drain(context: ModelContext) async -> Bool {
        let current = ImageInsights.version
        var descriptor = FetchDescriptor<Item>(
            predicate: #Predicate<Item> { $0.imageInsightsVersion < current },
            sortBy: [SortDescriptor(\.addedAt, order: .reverse)]
        )
        // Only the version is loaded here; each item's rest loads when its turn comes.
        descriptor.propertiesToFetch = [\.imageInsightsVersion]
        guard let ids = (try? context.fetch(descriptor))?.map(\.persistentModelID), !ids.isEmpty else { return false }
        var unsaved = 0
        var lastSave = ContinuousClock.now
        var handled = 0
        func flush() {
            guard unsaved > 0 else { return }
            try? context.save()
            unsaved = 0
            lastSave = .now
        }
        for id in ids {
            if Task.isCancelled || !BackgroundBudget.allowsLongWork { break }
            guard let item = context.model(for: id) as? Item, item.imageInsightsVersion < current else { continue }
            switch cover(of: item) {
            case .waiting:
                // Its cover hasn't downloaded yet: a later round picks it up.
                continue
            case .none:
                item.imageInsightsVersion = current
            case .data(let data):
                let result = await Task.detached(priority: .utility) { ImageInsights.read(data) }.value
                if Task.isCancelled { break }
                if let result { apply(result, to: item) }
                item.imageInsightsVersion = current
            }
            unsaved += 1
            handled += 1
            if unsaved >= saveBatchSize || ContinuousClock.now - lastSave >= saveBatchInterval { flush() }
            try? await Task.sleep(for: userIsActive ? .seconds(1) : .milliseconds(20))
        }
        flush()
        if handled > 0 { NSLog("Image insights: read %d items", handled) }
        return handled > 0
    }

    enum Cover { case none, waiting, data(Data) }

    /// The bytes to read: the primary image, else the first with bytes.
    static func cover(of item: Item) -> Cover {
        let images = item.images ?? []
        if let primary = images.first(where: \.isPrimary), let data = primary.data, !data.isEmpty { return .data(data) }
        if let data = images.lazy.compactMap(\.data).first(where: { !$0.isEmpty }) { return .data(data) }
        return images.contains(where: \.coverPending) ? .waiting : .none
    }

    /// Pixel colours replace every colour tag the person didn't add themselves (older AI
    /// and imported guesses included); the words and the exact colours go on the item.
    static func apply(_ result: ImageInsights.Result, to item: Item) {
        let current = item.tags
        var tags = current.filter { $0.category != "color" || $0.source == "manual" }
        let mine = Set(tags.filter { $0.category == "color" }.map { $0.name.lowercased() })
        for s in result.swatches where !mine.contains(s.name) {
            tags.append(ItemTag(name: s.name, category: "color", weight: ImageInsights.weight(forShare: s.share), source: "pixel"))
        }
        if tags != current { item.tags = tags }
        let palette = Item.encodePalette(result.swatches.map(\.hex))
        if item.paletteJSON != palette { item.paletteJSON = palette }
        if item.imageText != result.text { item.imageText = result.text }
    }

    /// True when someone used the keyboard or pointer in the last few seconds. iPhone and
    /// iPad have no such signal, so the pass always takes the slow pace there.
    private static var userIsActive: Bool {
        #if os(macOS)
        guard let anyInput = CGEventType(rawValue: ~0) else { return true }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput) < 5
        #else
        return true
        #endif
    }
}
