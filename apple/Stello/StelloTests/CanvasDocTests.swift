import Testing
import Foundation
import CoreGraphics
@testable import Stello

/// The canvas doc is shared with the web through /api/projects (src/lib/projects.js).
@Suite("Canvas doc")
@MainActor
struct CanvasDocTests {
    @Test func decodesAServerDocWithMissingArrays() throws {
        let json = #"{"name":"Moodboard","v":2,"cards":[{"slug":"a","x":10,"y":-20,"state":"use"}],"links":[{"id":"l1","a":"a","b":"b","kind":"influence","source":"web"}]}"#
        let doc = try JSONDecoder().decode(CanvasDoc.self, from: Data(json.utf8))
        #expect(doc.name == "Moodboard")
        #expect(doc.cards.first?.state == "use")
        #expect(doc.links.first?.kind == "influence")
        #expect(doc.groups.isEmpty && doc.notes.isEmpty && doc.dismissed.isEmpty)
    }

    @Test func roundTripKeepsLayer2Data() throws {
        var doc = CanvasDoc(name: "x")
        doc.notes = [.init(id: "n1", kind: "region", text: "this corner", slug: "a", rx: 0.2, ry: 0.8)]
        doc.groups = [.init(id: "g1", name: "Type", slugs: ["a", "b"])]
        let back = try JSONDecoder().decode(CanvasDoc.self, from: JSONEncoder().encode(doc))
        #expect(back == doc)
    }

    @Test func groupSumUpRoundTripsAndOldGroupsDecode() throws {
        var doc = CanvasDoc(name: "x")
        doc.groups = [.init(id: "g1", name: "Labels", slugs: ["a", "b"], summary: "Old-pharmacy labels.")]
        let back = try JSONDecoder().decode(CanvasDoc.self, from: JSONEncoder().encode(doc))
        #expect(back.groups.first?.summary == "Old-pharmacy labels.")
        let old = #"{"groups":[{"id":"g2","name":"Type","slugs":["a","b"]}]}"#
        let decoded = try JSONDecoder().decode(CanvasDoc.self, from: Data(old.utf8))
        #expect(decoded.groups.first?.summary == nil)
    }

    @Test func cardHeightMatchesTheWebClamp() {
        #expect(CanvasMetrics.cardHeight(imageWidth: 1000, imageHeight: 500, hasImage: true) == 137)
        #expect(CanvasMetrics.cardHeight(imageWidth: 100, imageHeight: 1000, hasImage: true) == (274 * 1.3).rounded())
        #expect(CanvasMetrics.cardHeight(imageWidth: nil, imageHeight: nil, hasImage: false) == (274 * 0.62).rounded())
    }
}
