import XCTest
@testable import Senapso

/// Canvases and saved views as files in the folder (folder-only plan step 6): CanvasFile must
/// give the same answers as the web's src/lib/folder-canvas.js for test/fixtures/folder-canvas.json
/// (CanvasFileFixtures). Web twin: test/folder-canvas.test.js.
final class CanvasFileTests: XCTestCase {
    private var fixtures: [String: Any] {
        try! JSONSerialization.jsonObject(with: Data(CanvasFileFixtures.json.utf8)) as! [String: Any]
    }

    func testFileNamesMatchTheWeb() {
        for c in fixtures["names"] as! [[String: Any]] {
            let taken = Set(c["taken"] as! [String])
            XCTAssertEqual(CanvasFile.fileName(c["name"] as! String, id: c["id"] as! String, taken: taken), c["expect"] as! String, c["name"] as! String)
        }
    }

    func testReadsMatchTheWeb() {
        for c in fixtures["reads"] as! [[String: Any]] {
            let name = c["name"] as! String
            let items = Set((c["items"] as? [String]) ?? ["blue-site", "red-font"])
            let got = CanvasFile.read(Data((c["text"] as! String).utf8), file: c["file"] as! String) { path in
                let s = CanvasStore.slugForPath(path)
                return s.flatMap { items.contains($0) ? $0 : nil }
            }
            guard let expect = c["expect"] as? [String: Any] else { XCTAssertNil(got, name); continue }
            guard let got else { XCTFail(name); continue }
            XCTAssertEqual(got.id, expect["id"] as? String, name)
            XCTAssertEqual(got.name, expect["name"] as? String, name)
            XCTAssertEqual(got.rev, expect["rev"] as? Int, name)
            let cards = (expect["cards"] as! [[Any]]).map { "\($0[0] as! String) \(($0[1] as! NSNumber).doubleValue) \(($0[2] as! NSNumber).doubleValue)" }
            XCTAssertEqual(got.doc.cards.map { "\($0.slug) \($0.x) \($0.y)" }, cards, name)
        }
    }

    func testWrittenFileReadsBack() throws {
        var doc = CanvasDoc(name: "Scapia")
        doc.cards = [.init(slug: "blue-site", x: 10, y: 20, note: "why", state: "use"), .init(slug: "no-file", x: 300, y: 0)]
        doc.links = [.init(id: "l1", a: "blue-site", b: "no-file", kind: "influence", source: "mac")]
        doc.groups = [.init(id: "g1", name: "Blues", slugs: ["blue-site", "no-file"], summary: "All blue")]
        doc.notes = [.init(id: "n1", kind: "note", text: "Look again", x: 5, y: 6)]
        let p = CanvasFile.Project(id: "abc123", name: "Scapia", rev: 7, updatedAt: "2026-12-03T00:00:00.000Z", doc: doc)
        let data = try XCTUnwrap(CanvasFile.data(p) { $0 == "blue-site" ? "items/2026/11/blue-site.md" : nil })
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let nodes = json["nodes"] as! [[String: Any]]
        XCTAssertTrue(nodes.contains { $0["type"] as? String == "file" && $0["file"] as? String == "items/2026/11/blue-site.md" })
        XCTAssertTrue(nodes.contains { $0["type"] as? String == "group" && $0["label"] as? String == "Blues" })
        XCTAssertEqual((json["edges"] as! [Any]).count, 1)
        let back = try XCTUnwrap(CanvasFile.read(data, file: "projects/Scapia.canvas") { _ in nil })
        XCTAssertEqual(back.id, "abc123")
        XCTAssertEqual(back.rev, 7)
        XCTAssertEqual(back.doc, doc)
    }
}
