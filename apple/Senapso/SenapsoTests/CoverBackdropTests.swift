import CoreGraphics
import XCTest
@testable import Senapso

/// SVG covers keep their see-through parts, and a light see-through picture gets the
/// dark card backdrop (option A, 2026-12-06). Other pictures are left as they are.
final class CoverBackdropTests: XCTestCase {
    /// RGBA (0...255, unpremultiplied enough for opaque/clear checks) at x, y from the top.
    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> [Int] {
        let w = image.width, h = image.height
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let i = (y * w + x) * 4
        return [Int(buf[i]), Int(buf[i + 1]), Int(buf[i + 2]), Int(buf[i + 3])]
    }

    private func svg(_ fill: String) -> Data {
        Data("""
        <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">\
        <rect x="0" y="0" width="100" height="40" fill="\(fill)"/></svg>
        """.utf8)
    }

    func testWhiteSVGDrawsRightWayUpOnTheBackdrop() throws {
        let image = try XCTUnwrap(CoverImageCache.svgThumbnail(data: svg("#fff"), maxPixels: 200))
        XCTAssertEqual(image.width, 200)
        XCTAssertEqual(pixel(image, 100, 10), [255, 255, 255, 255])   // the shape, at the top
        XCTAssertEqual(pixel(image, 100, 190), [0x1d, 0x1d, 0x1f, 255]) // the backdrop below it
    }

    func testDarkSVGKeepsItsSeeThroughParts() throws {
        let image = try XCTUnwrap(CoverImageCache.svgThumbnail(data: svg("#000"), maxPixels: 100))
        XCTAssertEqual(pixel(image, 50, 5)[3], 255)
        XCTAssertEqual(pixel(image, 50, 95)[3], 0)
    }

    func testNotSVGIsNil() {
        XCTAssertNil(CoverImageCache.svgThumbnail(data: Data("not an svg".utf8), maxPixels: 100))
    }

    func testOpaqueLightPictureGetsNoBackdrop() throws {
        let ctx = CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        let out = try XCTUnwrap(CoverImageCache.ownPixels(ctx.makeImage()!))
        XCTAssertEqual(pixel(out, 10, 10), [255, 255, 255, 255])
    }
}

/// Far-zoom thumbnails kept on disk between launches.
final class ThumbDiskCacheTests: XCTestCase {
    func testWritesAndReadsBack() throws {
        let key = "test-\(UUID().uuidString)"
        let ctx = CGContext(data: nil, width: 8, height: 6, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 6))
        XCTAssertFalse(ThumbDiskCache.has(key))
        ThumbDiskCache.write(ctx.makeImage()!, key: key)
        XCTAssertTrue(ThumbDiskCache.has(key))
        let back = try XCTUnwrap(ThumbDiskCache.read(key))
        XCTAssertEqual(back.width, 8); XCTAssertEqual(back.height, 6)
        try? FileManager.default.removeItem(at: ThumbDiskCache.url(key)!)
    }

    func testFileKeyChangesWithTheFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        try Data([1, 2, 3]).write(to: url)
        let id = UUID()
        let a = try XCTUnwrap(ThumbDiskCache.fileKey(id, url))
        try Data([1, 2, 3, 4]).write(to: url)
        XCTAssertNotEqual(a, ThumbDiskCache.fileKey(id, url))
        try? FileManager.default.removeItem(at: url)
    }
}
