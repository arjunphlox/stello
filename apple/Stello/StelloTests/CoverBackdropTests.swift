import CoreGraphics
import XCTest
@testable import Stello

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
