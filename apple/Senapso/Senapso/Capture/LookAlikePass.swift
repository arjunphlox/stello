import Foundation
import SwiftData
#if os(macOS)
import CoreGraphics
#endif

/// The background pass that makes every cover's fingerprint once (`LookPrint`, Dec 6 2026,
/// Apple apps only). Same rules as the colours pass (`ImageInsightsPass`): never part of
/// an import or a save, newest first, rests while someone uses the app, keeps its queue on
/// the items (`lookVersion`), and the iPhone works only while charging (`BackgroundBudget`).
///
/// The Mac does nearly all of it: iPhone and iPad wait `deviceHeadStart` after launch, by
/// which time iCloud has usually brought the Mac's fingerprints, so the same picture isn't
/// read on three devices (each device's read differs in the last byte, and two writes
/// of the same item would sync back and forth).
@MainActor
enum LookAlikePass {
    private static var isRunning = false

    static let saveBatchSize = 200
    static let saveBatchInterval: Duration = .seconds(120)
    static let idleCheck: Duration = .seconds(60)
    #if os(macOS)
    static let deviceHeadStart: Duration = .seconds(20)
    #else
    static let deviceHeadStart: Duration = .seconds(600)
    #endif

    /// Posted after each batch is saved, so open look-alike lists read the new fingerprints.
    static let didSave = Notification.Name("LookAlikePass.didSave")

    static func run(container: ModelContainer) async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        try? await Task.sleep(for: deviceHeadStart)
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
    static func drain(context: ModelContext) async -> Bool {
        let current = LookPrint.version
        var descriptor = FetchDescriptor<Item>(
            predicate: #Predicate<Item> { $0.lookVersion < current },
            sortBy: [SortDescriptor(\.addedAt, order: .reverse)]
        )
        descriptor.propertiesToFetch = [\.lookVersion]
        guard let ids = (try? context.fetch(descriptor))?.map(\.persistentModelID), !ids.isEmpty else { return false }
        var stats = Stats(waiting: ids.count)
        var unsaved = 0
        var lastSave = ContinuousClock.now
        func flush() {
            guard unsaved > 0 else { return }
            try? context.save()
            unsaved = 0
            lastSave = .now
            stats.saves += 1
            NotificationCenter.default.post(name: didSave, object: nil)
        }
        for id in ids {
            if Task.isCancelled || !BackgroundBudget.allowsLongWork { break }
            guard let item = context.model(for: id) as? Item, item.lookVersion < current else { stats.synced += 1; continue }
            let source = cover(of: item)
            let started = ContinuousClock.now
            let look: String?
            switch source {
            case .waiting:
                stats.away += 1
                continue
            case .none:
                look = nil
            case .data(let data):
                look = await Task.detached(priority: .utility) { LookPrint.make(data) }.value
            case .file(let url):
                look = await Task.detached(priority: .utility) { () -> String? in
                    guard let data = try? Data(contentsOf: url) else { return nil }
                    return LookPrint.make(data)
                }.value
            }
            if Task.isCancelled { break }
            // iCloud may have brought another device's fingerprint while this one was made.
            if item.lookVersion >= current { stats.synced += 1; continue }
            stats.compute += ContinuousClock.now - started
            if look != nil { stats.made += 1 } else { stats.none += 1 }
            if item.lookPrint != look { item.lookPrint = look }
            item.lookVersion = current
            unsaved += 1
            if unsaved >= saveBatchSize || ContinuousClock.now - lastSave >= saveBatchInterval { flush() }
            try? await Task.sleep(for: userIsActive ? .seconds(1) : .milliseconds(20))
        }
        flush()
        stats.note()
        return stats.made + stats.none > 0
    }

    enum Cover { case none, waiting, data(Data), file(URL) }

    /// The cover's bytes in the library, else its file in the folder (when it is on this
    /// device; one still in iCloud waits for a later round).
    static func cover(of item: Item) -> Cover {
        switch ImageInsightsPass.cover(of: item) {
        case .data(let data): return .data(data)
        case .waiting: return .waiting
        case .none:
            guard let url = FolderCovers.shared.url(for: item.id) else { return .none }
            return FolderCovers.isLocal(url) ? .file(url) : .waiting
        }
    }

    private static var userIsActive: Bool {
        #if os(macOS)
        guard let anyInput = CGEventType(rawValue: ~0) else { return true }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput) < 5
        #else
        return true
        #endif
    }

    /// What one round did, for checking on a device: Application Support/looks-last.txt.
    struct Stats {
        var waiting: Int
        var made = 0, none = 0, away = 0, synced = 0, saves = 0
        var compute: Duration = .zero
        let started = ContinuousClock.now

        func note() {
            guard made + none + synced > 0 else { return }
            let ms = { (d: Duration) in Int(d.components.seconds) * 1_000 + Int(d.components.attoseconds / 1_000_000_000_000_000) }
            let each = made + none > 0 ? ms(compute) / (made + none) : 0
            #if os(macOS)
            let device = "mac"
            #else
            let device = ProcessInfo.processInfo.isiOSAppOnMac ? "mac" : "ios"
            #endif
            let line = "\(ISO8601DateFormatter().string(from: .now)) device=\(device) waiting=\(waiting) made=\(made) no_picture=\(none) cover_not_here=\(away) came_from_icloud=\(synced) saves=\(saves) compute_ms=\(ms(compute)) per_item_ms=\(each) wall_s=\(ms(ContinuousClock.now - started) / 1000)\n"
            NSLog("Look-alikes: %@", line)
            guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
            let url = dir.appendingPathComponent("looks-last.txt")
            if let h = try? FileHandle(forWritingTo: url), (try? h.seekToEnd()) ?? 0 < 100_000 {
                h.write(Data(line.utf8)); try? h.close()
            } else {
                try? line.write(to: url, atomically: true, encoding: .utf8)
            }
        }
    }
}
