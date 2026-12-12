import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import Senapso

/// Look-alikes and copies (Dec 6 2026): the fingerprint's file form and the copy rule.
/// The web's `test/look-alikes.test.js` checks the same cases.
struct LookAlikesTests {
    @Test func encodeDecodeKeepsTheDirection() throws {
        let v: [Float] = (0..<LookPrint.length).map { Float(sin(Double($0))) * 0.05 }
        let text = try #require(LookPrint.encode(v))
        #expect(text.hasPrefix("v2:"))
        let back = try #require(LookPrint.decode(text))
        let norm = v.reduce(0) { $0 + $1 * $1 }.squareRoot()
        let unit = v.map { $0 / norm }
        #expect(LookPrint.likeness(unit, back) > 0.999)
        #expect(LookPrint.decode("v1:AAAA") == nil)
    }

    @Test func samePictureMakesTheSameFingerprintAndADifferentOneDoesnt() throws {
        let a = try #require(png(stripes: 4)), b = try #require(png(stripes: 4, size: 300))
        let c = try #require(png(stripes: 1, flip: true))
        let fa = try #require(LookPrint.make(a).flatMap(LookPrint.decode))
        let fb = try #require(LookPrint.make(b).flatMap(LookPrint.decode))
        let fc = try #require(LookPrint.make(c).flatMap(LookPrint.decode))
        #expect(LookPrint.likeness(fa, fb) >= LookAlikeRules.copy)
        #expect(LookPrint.likeness(fa, fc) < LookPrint.likeness(fa, fb))
    }

    @Test func linksCompareWithoutSchemeWwwQueryOrSlash() {
        #expect(LookAlikeRules.link("https://www.Example.com/a/?x=1#top") == "example.com/a")
        #expect(LookAlikeRules.link(nil) == "")
    }

    @Test func copyRuleKeepsStockPicturesApart() {
        typealias E = LookAlikeRules.Entry
        let e = { (l: String) in E(id: UUID(), slug: l, link: l) }
        // 0–1 same link; 2 bare + 3 linked; 4..8 one stock picture over five links, 9 bare.
        let entries = [e("a.com"), e("a.com"), e(""), e("b.com/post"),
                       e("fonts/1"), e("fonts/2"), e("fonts/3"), e("fonts/4"), e("fonts/5"), e("")]
        var pairs = [(0, 1), (2, 3)]
        let stock = [4, 5, 6, 7, 8, 9]
        for i in stock.indices { for j in stock.indices where j > i { pairs.append((stock[i], stock[j])) } }
        let groups = LookAlikeRules.copyGroups(entries, pairs: pairs)
        #expect(groups == [[0, 1], [2, 3]])
    }

    private func png(stripes: Int, size: Int = 200, flip: Bool = false) -> Data? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.setFillColor(CGColor(red: 0.95, green: 0.9, blue: 0.2, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        ctx.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.7, alpha: 1))
        let w = CGFloat(size) / CGFloat(stripes * 2)
        for i in 0..<stripes {
            let r = flip ? CGRect(x: 0, y: CGFloat(i) * w * 2, width: CGFloat(size) / 2, height: w)
                         : CGRect(x: CGFloat(i) * w * 2, y: 0, width: w, height: CGFloat(size))
            ctx.fill(r)
        }
        if flip { ctx.setFillColor(CGColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1)); ctx.fillEllipse(in: CGRect(x: size / 2, y: size / 2, width: size / 3, height: size / 3)) }
        guard let image = ctx.makeImage() else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}
