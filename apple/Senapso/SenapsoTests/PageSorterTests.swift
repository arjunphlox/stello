import Testing
import Foundation
import SwiftData
@testable import Senapso

/// Tool metadata as the tool reader sends it: its empty shape always carries these
/// keys (`src/lib/readers/tool.js`), which `ToolMeta`'s synthesized decoder requires.
private func toolMetadata(_ fields: [String: Any]) -> [String: Any] {
    var meta: [String: Any] = ["platforms": [String](), "platformsAreGuess": false, "pricingIsGuess": false, "topics": [String]()]
    meta.merge(fields) { _, new in new }
    return meta
}

// MARK: - PageRead parsing

@Suite("Page read: reader answers")
struct PageReadParsingTests {

    @Test("Kind, trimmed text fields, gone status, confidence")
    func fields() throws {
        let read = try #require(PageRead(json: [
            "kind": "tool",
            "title": "  Things 3 ",
            "summary": "",
            "domain": "culturedcode.com",
            "status": "gone",
            "confidence": 0.8,
        ]))
        #expect(read.kind == .tool)
        #expect(read.title == "Things 3")
        #expect(read.summary == nil)
        #expect(read.extractedText == nil)
        #expect(read.domain == "culturedcode.com")
        #expect(read.isGone)
        #expect(read.confidence == 0.8)
    }

    @Test("Metadata object becomes a JSON string the meta structs decode")
    func metadataJSON() throws {
        let read = try #require(PageRead(json: [
            "kind": "tool",
            "metadata": toolMetadata(["name": "Things 3", "platforms": ["macOS", "iOS"], "subtype": "app"]),
        ]))
        let json = try #require(read.metadataJSON)
        #expect(json.contains(#""name":"Things 3""#))
        let meta = try #require(read.meta(ToolMeta.self))
        #expect(meta.name == "Things 3")
        #expect(meta.platforms == ["macOS", "iOS"])
        #expect(meta.subtype == "app")
        // A partial object (keys the Swift struct requires missing) doesn't decode.
        let partial = try #require(PageRead(json: ["kind": "tool", "metadata": ["name": "Things 3"]]))
        #expect(partial.meta(ToolMeta.self) == nil)
    }

    @Test("No metadata, or null, leaves metadataJSON nil")
    func noMetadata() throws {
        #expect(try #require(PageRead(json: ["kind": "link"])).metadataJSON == nil)
        #expect(try #require(PageRead(json: ["kind": "link", "metadata": NSNull()])).metadataJSON == nil)
        #expect(try #require(PageRead(json: ["kind": "link"])).meta(ToolMeta.self) == nil)
    }

    @Test("Images: urls in order, source, fallbacks; bad entries dropped; og by default")
    func images() throws {
        let read = try #require(PageRead(json: [
            "kind": "book",
            "images": [
                "urls": ["https://example.com/cover.jpg", "https://example.com/2.jpg"],
                "source": "product",
                "fallbacks": ["https://covers.openlibrary.org/b/isbn/9780262033848-L.jpg"],
            ],
        ]))
        #expect(read.imageURLs.map(\.absoluteString) == ["https://example.com/cover.jpg", "https://example.com/2.jpg"])
        #expect(read.imageSource == "product")
        #expect(read.fallbackImageURLs.count == 1)

        let bare = try #require(PageRead(json: ["kind": "article"]))
        #expect(bare.imageURLs.isEmpty)
        #expect(bare.imageSource == "og")
        #expect(bare.fallbackImageURLs.isEmpty)
        #expect(!bare.isGone)
        #expect(bare.confidence == 0)
    }

    @Test("An error answer, a missing or unknown kind → nil")
    func errors() {
        #expect(PageRead(json: ["error": "Unauthorized"]) == nil)
        #expect(PageRead(json: ["error": "bad html", "kind": "article"]) == nil)
        #expect(PageRead(json: [:]) == nil)
        #expect(PageRead(json: ["kind": "spaceship"]) == nil)
    }
}

// MARK: - Sorting on the device

/// The readers run in JavaScriptCore from the bundled `senapso-engine.js`: no account, no
/// Worker. These pages need no lookups, so nothing here touches the network.
@Suite("Page sorter: the readers on the device")
struct PageSorterEngineTests {

    private func page(_ html: String, status: Int = 200) -> PageFetchResult {
        PageFetchResult(html: html, og: CaptureService.parseOG(html: html, baseURL: URL(string: "https://example.com/")!), statusCode: status)
    }

    @Test("The engine ships in the app bundle")
    func bundled() {
        #expect(PageSorter.canSort)
    }

    @Test("A Course JSON-LD page sorts as a course, with fields")
    func course() async throws {
        let html = #"<html><head><script type="application/ld+json">{"@type":"Course","name":"Motion basics","provider":{"@type":"Organization","name":"Motion Lab"}}</script></head><body></body></html>"#
        let read = try #require(await PageSorter.read(url: URL(string: "https://example.com/motion-basics")!, page: page(html)))
        #expect(read.kind == .course)
        #expect(read.title == "Motion basics")
        #expect(read.metadataJSON?.contains("Motion Lab") == true)
    }

    @Test("Kind only (import): no fields")
    func kindOnly() async throws {
        let html = #"<html><head><meta property="og:type" content="article"><meta property="og:title" content="Notes"></head><body><p>Text</p></body></html>"#
        let read = try #require(await PageSorter.read(url: URL(string: "https://example.com/notes/one")!, page: page(html), kindOnly: true))
        #expect(read.metadataJSON == nil)
    }

    @Test("No page: the URL decides (an Instagram post), and a gone page is marked")
    func urlOnlyAndGone() async throws {
        let post = try #require(await PageSorter.read(url: URL(string: "https://www.instagram.com/p/C1abcDEF/")!, page: nil))
        #expect(post.kind == .post)
        let gone = try #require(await PageSorter.read(url: URL(string: "https://example.org/old")!, page: page("<html><head><title>Not found</title></head></html>", status: 404)))
        #expect(gone.isGone)
    }

    @Test("Many reads at once all answer")
    func concurrent() async {
        let urls = (0..<40).map { URL(string: "https://example.com/p/\($0)")! }
        let kinds = await withTaskGroup(of: ItemKind?.self) { group in
            for url in urls { group.addTask { await PageSorter.read(url: url, page: nil, kindOnly: true)?.kind } }
            return await group.reduce(into: [ItemKind?]()) { $0.append($1) }
        }
        #expect(kinds.count == 40)
        #expect(kinds.allSatisfy { $0 == .link })
    }

    @Test("Text decodes like the web: UTF-8, a cut character dropped, else Windows-1252")
    func decode() {
        #expect(SorterEngine.decode(Data("café".utf8)) == "café")
        #expect(SorterEngine.decode(Data("café".utf8).dropLast()) == "caf")
        #expect(SorterEngine.decode(Data([0x63, 0x61, 0x66, 0xE9, 0x20, 0x41, 0x42, 0x43, 0x44])) == "café ABCD")
    }
}

// MARK: - canApply / applyFreshRead

@Suite("Enrich: which fresh reads may be stored")
struct EnrichmentCanApplyTests {

    private func read(_ kind: String, metadata: [String: Any]? = [:]) -> PageRead {
        var json: [String: Any] = ["kind": kind]
        if let metadata { json["metadata"] = metadata }
        return PageRead(json: json)!
    }

    @Test("A plain link may become a tool; an empty kind counts as a link")
    @MainActor
    func linkToTool() {
        #expect(EnrichmentService.canApply(read("tool"), to: Item(title: "x", kind: ItemKind.link.rawValue)))
        #expect(EnrichmentService.canApply(read("tool"), to: Item(title: "x", kind: "")))
    }

    @Test("A product may migrate to a resource; the same kind reads again")
    @MainActor
    func productToResource() {
        #expect(EnrichmentService.canApply(read("resource"), to: Item(title: "x", kind: ItemKind.product.rawValue)))
        #expect(EnrichmentService.canApply(read("product"), to: Item(title: "x", kind: ItemKind.product.rawValue)))
        // Not a listed migration.
        #expect(!EnrichmentService.canApply(read("product"), to: Item(title: "x", kind: ItemKind.resource.rawValue)))
    }

    @Test("A curated kind (typeface) is never flipped to a tool")
    @MainActor
    func typefaceRefused() {
        #expect(!EnrichmentService.canApply(read("tool"), to: Item(title: "x", kind: ItemKind.typeface.rawValue)))
    }

    @Test("A link read, or a read without metadata, is never stored")
    @MainActor
    func linkReadRefused() {
        #expect(!EnrichmentService.canApply(read("link"), to: Item(title: "x", kind: ItemKind.link.rawValue)))
        #expect(!EnrichmentService.canApply(read("link"), to: Item(title: "x", kind: ItemKind.tool.rawValue)))
        #expect(!EnrichmentService.canApply(read("tool", metadata: nil), to: Item(title: "x", kind: ItemKind.link.rawValue)))
    }

    @Test("applyFreshRead turns a link into a tool and keeps a read value the refetch lost")
    @MainActor
    func applyToLink() async throws {
        let context = ModelContext(try SenapsoStore.makeInMemoryContainer())
        let item = Item(title: "Things", sourceURL: "https://culturedcode.com/things/", kind: ItemKind.link.rawValue)
        context.insert(item)

        await EnrichmentService.applyFreshRead(
            read("tool", metadata: toolMetadata(["name": "Things 3", "category": "Productivity"])), to: item, context: context
        )
        #expect(item.kind == ItemKind.tool.rawValue)
        #expect(item.toolMeta()?.name == "Things 3")

        // A later read that gets less (bot wall) keeps what the first read found.
        await EnrichmentService.applyFreshRead(read("tool", metadata: toolMetadata(["name": "Things 3"])), to: item, context: context)
        #expect(item.toolMeta()?.category == "Productivity")

        // A typeface never takes a tool read.
        let typeface = Item(title: "Inter", kind: ItemKind.typeface.rawValue)
        context.insert(typeface)
        await EnrichmentService.applyFreshRead(read("tool", metadata: toolMetadata(["name": "Inter"])), to: typeface, context: context)
        #expect(typeface.kind == ItemKind.typeface.rawValue)
        #expect(typeface.metadataJSON == nil)
    }
}

@Suite("Bot-check pages")
struct BotCheckTests {

    private func page(_ html: String, status: Int = 200, finalURL: String? = nil) -> PageFetchResult {
        PageFetchResult(
            html: html,
            og: CaptureService.parseOG(html: html, baseURL: URL(string: "https://example.com/")!),
            statusCode: status,
            finalURL: finalURL.flatMap(URL.init(string:))
        )
    }

    @Test("Open Library's human check is spotted by its title and by its address")
    func openLibrary() {
        let html = "<html><head><title>Human Verification | Open Library</title></head><body><h1>Verify you are human</h1></body></html>"
        #expect(page(html).isBotCheck)
        #expect(page("<html><head><title>Open Library</title></head></html>",
                     finalURL: "https://openlibrary.org/verify_human?next=/works/OL45804W").isBotCheck)
    }

    @Test("Cloudflare's wait page is spotted")
    func cloudflare() {
        #expect(page("<html><head><title>Just a moment...</title></head></html>", status: 403).isBotCheck)
        #expect(page("<html><head><title>example.com</title></head><body><script>window._cf_chl_opt={}</script></body></html>",
                     status: 503).isBotCheck)
    }

    @Test("Real pages are not bot checks")
    func realPages() {
        #expect(!page("<html><head><title>Fantastic Mr Fox | Open Library</title></head></html>").isBotCheck)
        #expect(!page("<html><head><title>Human verification in AI products — UX Collective</title></head></html>").isBotCheck)
        // A normal page that loads a captcha widget on a form is still the page.
        #expect(!page("<html><head><title>Contact</title></head><body><div class=\"g-recaptcha\"></div></body></html>").isBotCheck)
    }
}
