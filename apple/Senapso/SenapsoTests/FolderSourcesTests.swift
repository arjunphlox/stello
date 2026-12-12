import XCTest
@testable import Senapso

/// Folder sources (folder engine plan 4b): header ids, skipped folders, the scan and
/// display paths. Web twin: test/folders.test.js.
final class FolderSourcesTests: XCTestCase {
    func testHeaderIDReadsOnlyTheHeader() {
        XCTAssertEqual(FolderScanner.headerID("---\nid: \"AB-1\"\ntitle: \"T\"\n---\nbody"), "ab-1")
        XCTAssertEqual(FolderScanner.headerID("---\r\ntitle: \"T\"\r\nid: \"b-2\"\r\n---\r\n"), "b-2")
        XCTAssertNil(FolderScanner.headerID("---\ntitle: \"T\"\n---\nid: \"body\"\n"))
        XCTAssertNil(FolderScanner.headerID("# note\nid: \"x\""))
        XCTAssertNil(FolderScanner.headerID(""))
    }

    func testSkipsMediaProjectsAndDotFolders() {
        for name in ["media", "projects", ".senapso-v1", ".trash"] { XCTAssertTrue(FolderScanner.skipsDirectory(name), name) }
        for name in ["items", "people", "places", "2026"] { XCTAssertFalse(FolderScanner.skipsDirectory(name), name) }
    }

    /// The one rule (FolderShow): a Senapso file that can't be read is kept as a plain card,
    /// a note of the person's own is not.
    func testScanKeepsUnreadableSenapsoFilesAsPlainCards() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("items/2026/12"), withIntermediateDirectories: true)
        try "---\ntitle: \"Pathport\"\n---\n".write(to: root.appendingPathComponent("items/2026/12/Pathport.md"), atomically: true, encoding: .utf8)
        try "# Shopping".write(to: root.appendingPathComponent("Shopping.md"), atomically: true, encoding: .utf8)
        let (result, _, _, broken) = FolderScanner.scanCounting(root: root, previous: [:], previousFound: [:], ingest: false)
        guard case .success(let files, _) = result else { return XCTFail("scan failed") }
        XCTAssertTrue(files.isEmpty)
        XCTAssertEqual(broken.mapValues(\.reason), ["items/2026/12/Pathport.md": "no-id"])
    }

    func testScanIndexesItemFilesAndReusesUnchangedOnes() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default
        try fm.createDirectory(at: root.appendingPathComponent("items/2026/11"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("media/x"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent(".senapso-v1"), withIntermediateDirectories: true)
        try "---\nid: \"aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee\"\n---\n".write(to: root.appendingPathComponent("items/2026/11/a.md"), atomically: true, encoding: .utf8)
        try "---\nid: \"m\"\n---\n".write(to: root.appendingPathComponent("media/x/m.md"), atomically: true, encoding: .utf8)
        try "---\nid: \"old\"\n---\n".write(to: root.appendingPathComponent(".senapso-v1/o.md"), atomically: true, encoding: .utf8)
        try "plain note".write(to: root.appendingPathComponent("notes.md"), atomically: true, encoding: .utf8)

        guard case .success(let first, _) = FolderScanner.scan(root: root, previous: [:]) else { return XCTFail("scan failed") }
        XCTAssertEqual(first.mapValues(\.id), ["items/2026/11/a.md": "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"])

        // An unchanged file keeps its old entry (not re-read).
        var seeded = first
        seeded["items/2026/11/a.md"]?.id = "cached"
        guard case .success(let second, _) = FolderScanner.scan(root: root, previous: seeded) else { return XCTFail("rescan failed") }
        XCTAssertEqual(second["items/2026/11/a.md"]?.id, "cached")

        let missing = FolderScanner.scan(root: root.appendingPathComponent("gone"), previous: [:])
        if case .success = missing { XCTFail("a missing folder should fail") }
    }

    func testScanKeepsTheCoverAndReadsItOnceForOldEntries() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appendingPathComponent("items/2026/11"), withIntermediateDirectories: true)
        let id = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
        try "---\nid: \"\(id)\"\ncover: \"../../../media/a/1.jpg\"\n---\n".write(to: root.appendingPathComponent("items/2026/11/a.md"), atomically: true, encoding: .utf8)
        try "---\nid: \"bbbbbbbb-bbbb-4ccc-8ddd-eeeeeeeeeeee\"\ncover: null\n---\n".write(to: root.appendingPathComponent("items/2026/11/b.md"), atomically: true, encoding: .utf8)

        guard case .success(let first, let changed) = FolderScanner.scan(root: root, previous: [:]) else { return XCTFail("scan failed") }
        XCTAssertEqual(first["items/2026/11/a.md"]?.cover, "../../../media/a/1.jpg")
        XCTAssertEqual(first["items/2026/11/b.md"]?.cover, "")
        XCTAssertEqual(changed.count, 2)

        // An entry saved before covers were kept: the cover is read, the file isn't "changed".
        var old = first
        old["items/2026/11/a.md"]?.cover = nil
        guard case .success(let second, let changedAgain) = FolderScanner.scan(root: root, previous: old) else { return XCTFail("rescan failed") }
        XCTAssertEqual(second["items/2026/11/a.md"]?.cover, "../../../media/a/1.jpg")
        XCTAssertTrue(changedAgain.isEmpty)
    }

    func testCoverPathIsWorkedOutFromTheItemFile() {
        XCTAssertEqual(FolderSources.coverPath(file: "items/2026/11/a.md", cover: "../../../media/a/1.jpg"), "media/a/1.jpg")
        XCTAssertEqual(FolderSources.coverPath(file: "a.md", cover: "./media/a/1.jpg"), "media/a/1.jpg")
        XCTAssertNil(FolderSources.coverPath(file: "a.md", cover: "../outside.jpg"))
    }

    func testDisplayPathNamesTheService() {
        XCTAssertEqual(FolderSources.displayPath(URL(fileURLWithPath: "/Users/a/Library/Mobile Documents/com~apple~CloudDocs/Senapso")), "iCloud Drive/Senapso")
        XCTAssertEqual(FolderSources.displayPath(URL(fileURLWithPath: "/Users/a/Library/CloudStorage/Dropbox/Senapso")), "Dropbox/Senapso")
        XCTAssertEqual(FolderSources.displayPath(URL(fileURLWithPath: "/Users/a/Library/CloudStorage/GoogleDrive-a@b.com/My Drive/Senapso")), "Google Drive/My Drive/Senapso")
    }

    /// Senapso Dev (Debug builds, so these tests) never opens the real library (Dec 6 2026).
    func testTestCopiesStayOutOfRealFolders() {
        let refused: [(String, String)] = [
            ("iCloud Drive/Senapso Library", "Senapso Library"),
            ("iCloud Drive/Senapso", "Senapso"),
            ("iCloud Drive", "iCloud Drive"),
            ("Dropbox/Notes", "Notes"),
            ("~/Documents/Senapso Library", "Senapso Library"),
            ("~/Documents/senapso library", "senapso library"),
        ]
        for (place, name) in refused {
            XCTAssertTrue(FolderSources.refusedForTestCopies(place: place, name: name), place)
        }
        XCTAssertFalse(FolderSources.refusedForTestCopies(place: "~/Documents/Senapso PDF video test", name: "Senapso PDF video test"))
        XCTAssertFalse(FolderSources.refusedForTestCopies(place: "~/Documents/Senapso Dev Library", name: "Senapso Dev Library"))
        XCTAssertTrue(FolderSources.devRefuses(URL(fileURLWithPath: "/Users/a/Library/Mobile Documents/com~apple~CloudDocs/Senapso Library")))
        XCTAssertTrue(FolderSources.devRefuses(URL(fileURLWithPath: "/Users/a/Library/CloudStorage/Dropbox/Senapso")))
        XCTAssertFalse(FolderSources.devRefuses(URL(fileURLWithPath: "/tmp/senapso-test-folder")))
    }
}
