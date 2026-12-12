import Testing
import Foundation
import SwiftData
@testable import Senapso

@Suite("Revisit tracking")
struct RevisitTrackingTests {

    @Test("Opening sets lastOpenedAt and increments openCount")
    func openingSetsFields() throws {
        SenapsoStore.resetRevisitSession()
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Revisit me")
        context.insert(item)

        let updatedAtBefore = item.updatedAt
        SenapsoStore.recordOpen(for: item)

        #expect(item.openCount == 1)
        #expect(item.lastOpenedAt != nil)
        #expect(item.updatedAt == updatedAtBefore)
    }

    @Test("Second open in same session does not double-count")
    func sameSessionDebounced() throws {
        SenapsoStore.resetRevisitSession()
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Revisit me")
        context.insert(item)

        SenapsoStore.recordOpen(for: item)
        let firstOpenedAt = item.lastOpenedAt
        SenapsoStore.recordOpen(for: item)

        #expect(item.openCount == 1)
        #expect(item.lastOpenedAt == firstOpenedAt)
    }

    @Test("Fresh session increments openCount again")
    func newSessionIncrementsAgain() throws {
        SenapsoStore.resetRevisitSession()
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Revisit me")
        context.insert(item)

        SenapsoStore.recordOpen(for: item)
        SenapsoStore.resetRevisitSession()
        SenapsoStore.recordOpen(for: item)

        #expect(item.openCount == 2)
        #expect(item.lastOpenedAt != nil)
    }

    @Test("Consecutive different-item opens each record, same-item re-open stays debounced")
    func consecutiveDifferentItemsEachRecord() throws {
        SenapsoStore.resetRevisitSession()
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let itemA = Item(title: "Item A")
        let itemB = Item(title: "Item B")
        let itemC = Item(title: "Item C")
        context.insert(itemA)
        context.insert(itemB)
        context.insert(itemC)

        // Simulates browsing through a panel/list: DetailView mounts for each
        // item identity change (e.g. panel selection change, related-item nav).
        SenapsoStore.recordOpen(for: itemA)
        SenapsoStore.recordOpen(for: itemB)
        SenapsoStore.recordOpen(for: itemC)

        #expect(itemA.openCount == 1)
        #expect(itemB.openCount == 1)
        #expect(itemC.openCount == 1)

        // Re-opening an already-opened item in the same session stays debounced.
        let itemALastOpened = itemA.lastOpenedAt
        SenapsoStore.recordOpen(for: itemA)

        #expect(itemA.openCount == 1)
        #expect(itemA.lastOpenedAt == itemALastOpened)
    }
}
