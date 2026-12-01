import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
import UniformTypeIdentifiers
@testable import Stello

/// Colours and words read from a cover's pixels (ImageInsights + ImageInsightsPass).
@Suite("Image insights")
struct ImageInsightsTests {

    /// A PNG of horizontal bands, each a colour over a share of the height.
    static func bands(_ bands: [(hex: String, share: Double)], size: Int = 200) -> Data {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        var y = 0.0
        for b in bands {
            let c = ImageInsights.rgb(hex: b.hex)!
            ctx.setFillColor(red: c.r, green: c.g, blue: c.b, alpha: 1)
            let h = b.share * Double(size)
            ctx.fill(CGRect(x: 0, y: y, width: Double(size), height: h))
            y += h
        }
        let out = NSMutableData()
        let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
        return out as Data
    }

    @Test("Names common colours by their nearest shared name")
    func names() {
        func name(_ hex: String) -> String { ColourNames.nearest(toLab: ImageInsights.lab(ImageInsights.rgb(hex: hex)!)) }
        #expect(name("#ffffff") == "white")
        #expect(name("#000000") == "black")
        #expect(name("#1c1c1e") == "black")
        #expect(name("#ff0000") == "red")
        #expect(name("#007aff") == "blue")
        #expect(name("#34c759") == "green")
        #expect(name("#ffa500") == "orange")
        #expect(name("#800080") == "purple")
        #expect(name("#000080") == "navy")
        #expect(name("#808080") == "gray")
        // Every name written has a swatch on cards and the canvas.
        for p in ColourNames.prototypes { #expect(ColourNames.hex(for: p.name) != nil, "\(p.name)") }
    }

    @Test("Main colours come biggest first with their shares; tiny ones are dropped")
    func palette() throws {
        let data = Self.bands([("#1f2f6b", 0.6), ("#ffbf00", 0.37), ("#e02020", 0.03)])
        let result = try #require(ImageInsights.read(data))
        #expect(result.swatches.map(\.name) == ["navy", "amber"])
        #expect(abs(result.swatches[0].share - 0.6) < 0.05)
        #expect(result.swatches.allSatisfy { $0.hex.hasPrefix("#") && $0.hex.count == 7 })
        #expect(result.text == nil)
    }

    @Test("Weights let a quarter-of-the-image colour count as a main colour")
    func weights() {
        #expect(ImageInsights.weight(forShare: 0.25) == 0.5)
        #expect(ImageInsights.weight(forShare: 1) == 1)
        #expect(ImageInsights.weight(forShare: 0.09) >= 0.3)
    }

    @Test("Text is de-duplicated, capped, and dropped when it isn't words")
    func cleanText() {
        #expect(ImageInsights.cleanText(["Hello", "hello", "World"]) == "Hello\nWorld")
        #expect(ImageInsights.cleanText(["1", "·"]) == nil)
        let long = Array(repeating: String(repeating: "a", count: 100), count: 40).enumerated().map { "\($0)\($1)" }
        #expect((ImageInsights.cleanText(long)?.count ?? 0) == ImageInsights.maxTextLength)
    }

    @Test("Pixel colours replace AI and imported colour tags, keep the person's own")
    @MainActor
    func applyReplacesGuesses() throws {
        let container = try StelloStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Poster")
        context.insert(item)
        item.tags = [
            ItemTag(name: "burgundy", category: "color", weight: 0.9, source: "ai"),
            ItemTag(name: "teal", category: "color", weight: 0.6, source: "import"),
            ItemTag(name: "pink", category: "color", weight: 1, source: "manual"),
            ItemTag(name: "editorial", category: "style", weight: 0.8, source: "ai"),
        ]
        let result = ImageInsights.Result(swatches: [
            .init(hex: "#1f2f6b", name: "navy", share: 0.6),
            .init(hex: "#ff4fa3", name: "pink", share: 0.2),
        ], text: "SALE 50%")
        ImageInsightsPass.apply(result, to: item)
        let colours = item.tags.filter { $0.category == "color" }
        #expect(Set(colours.map(\.name)) == ["pink", "navy"])
        #expect(colours.first { $0.name == "pink" }?.source == "manual")
        #expect(colours.first { $0.name == "navy" }?.source == "pixel")
        #expect(item.tags.contains { $0.name == "editorial" })
        #expect(ImageInsightsPass.palette(of: item) == ["#1f2f6b", "#ff4fa3"])
        #expect(item.imageText == "SALE 50%")
    }

    @Test("The pass reads waiting items once and marks items without a cover")
    @MainActor
    func drain() async throws {
        let container = try StelloStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let withCover = Item(title: "Cover")
        let bare = Item(title: "Text only")
        context.insert(withCover)
        context.insert(bare)
        let image = ItemImage(data: Self.bands([("#008080", 1)]), isPrimary: true)
        context.insert(image)
        image.item = withCover
        try context.save()

        let work = ModelContext(container)
        #expect(await ImageInsightsPass.drain(context: work))
        #expect(await ImageInsightsPass.drain(context: work) == false)
        let items = try ModelContext(container).fetch(FetchDescriptor<Item>())
        #expect(items.allSatisfy { $0.imageInsightsVersion == ImageInsights.version })
        let read = try #require(items.first { $0.title == "Cover" })
        #expect(read.tags.contains { $0.category == "color" && $0.name == "teal" && $0.source == "pixel" })
    }

    @Test("Palette and image text go into the item's file and come back from it")
    @MainActor
    func fileRoundTrip() throws {
        let container = try StelloStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Screenshot")
        context.insert(item)
        item.paletteJSON = ImageInsightsPass.paletteJSON(["#ffffff", "#0a84ff"])
        item.imageText = "Sign in\nForgot password?"
        let (wire, exts) = FolderSources.wire(item)
        var paths = Set<String>()
        let out = FolderWriter.itemFile(wire, entities: [], paths: &paths, existing: nil, localExts: exts)
        #expect(out.text.contains("palette: [\"#ffffff\",\"#0a84ff\"]"))
        #expect(out.text.contains("image_text: \"Sign in\\nForgot password?\""))

        let made = try #require(FolderReader.itemFromFile(out.text, path: out.path, entities: [], modified: 0))
        var fields = made.fields
        fields["id"] = .string(made.id)
        let row = try #require((FolderReader.plain(.object(fields)) as? [String: Any]).flatMap(SyncWire.Row.init))
        let copy = Item(title: "")
        context.insert(copy)
        SyncWire.apply(row, to: copy, skipping: [])
        #expect(ImageInsightsPass.palette(of: copy) == ["#ffffff", "#0a84ff"])
        #expect(copy.imageText == "Sign in\nForgot password?")
        #expect(copy.imageInsightsVersion == ImageInsights.version)
    }
}
