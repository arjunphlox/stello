import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Vision

/// What an item's cover shows, read on the device from its own pixels (Dec 1 2026, Apple
/// apps only): its main colours (a small k-means over a 64 px copy) and the words in it
/// (Vision text recognition, the engine behind Live Text). Pure compute with no SwiftData,
/// so it runs off the main thread; `ImageInsightsPass` feeds it and stores the results.
nonisolated enum ImageInsights {
    /// Bump to re-read every item (`Item.imageInsightsVersion`).
    static let version = Item.currentImageInsightsVersion

    struct Swatch: Equatable, Sendable {
        /// The colour itself, `#rrggbb`.
        var hex: String
        /// The nearest shared colour name (`ColourNames`), used as the item's colour tag.
        var name: String
        /// Part of the image it covers, 0–1.
        var share: Double
    }

    struct Result: Equatable, Sendable {
        var swatches: [Swatch]
        var text: String?
    }

    /// Colours and words of an encoded image, or nil when it doesn't decode.
    static func read(_ data: Data) -> Result? {
        guard let small = downscaled(data, maxPixels: 64) else { return nil }
        let swatches = palette(of: small)
        // Text needs detail: read it from a copy up to 2000 px on the long side.
        let text = downscaled(data, maxPixels: 2000).flatMap(recognizeText)
        return Result(swatches: swatches, text: text)
    }

    // MARK: - Colours

    /// A colour below this share of the image isn't one of its main colours.
    static let minShare = 0.06
    static let maxSwatches = 4

    /// The image's main colours, biggest first, at most `maxSwatches`. Clusters that land
    /// on the same name are merged (the biggest one's colour is kept).
    static func palette(of image: CGImage) -> [Swatch] {
        let pixels = rgbPixels(image)
        guard !pixels.isEmpty else { return [] }
        let clusters = kMeans(pixels.map(lab), k: 6)
        var byName: [String: Swatch] = [:]
        var order: [String] = []
        for c in clusters.sorted(by: { $0.count > $1.count }) {
            let share = Double(c.count) / Double(pixels.count)
            let rgb = rgbFromLab(c.centre)
            let name = ColourNames.nearest(toLab: c.centre)
            if var s = byName[name] { s.share += share; byName[name] = s }
            else { byName[name] = Swatch(hex: hex(rgb), name: name, share: share); order.append(name) }
        }
        return order.compactMap { byName[$0] }
            .filter { $0.share >= minShare }
            .sorted { $0.share > $1.share }
            .prefix(maxSwatches)
            .map { var s = $0; s.share = (s.share * 100).rounded() / 100; return s }
    }

    /// A colour tag's weight from its share: a colour filling a quarter of the image reads
    /// as 0.5, so main colours clear the 0.3 bar the canvas uses for "same colour".
    static func weight(forShare share: Double) -> Double {
        (min(1, share.squareRoot()) * 100).rounded() / 100
    }

    typealias RGB = (r: Double, g: Double, b: Double)
    typealias Lab = (l: Double, a: Double, b: Double)

    /// sRGB pixels 0–1, skipping mostly see-through ones.
    static func rgbPixels(_ image: CGImage) -> [RGB] {
        let w = image.width, h = image.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = bytes.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return [] }
        var out: [RGB] = []
        out.reserveCapacity(w * h)
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let a = Double(bytes[i + 3])
            guard a >= 128 else { continue }
            out.append((Double(bytes[i]) / a, Double(bytes[i + 1]) / a, Double(bytes[i + 2]) / a))
        }
        return out
    }

    struct Cluster { var centre: Lab; var count: Int }

    /// Plain k-means in Lab space, seeded by farthest points so the same image always gives
    /// the same colours.
    static func kMeans(_ points: [Lab], k: Int, passes: Int = 8) -> [Cluster] {
        guard !points.isEmpty else { return [] }
        var centres: [Lab] = [points[points.count / 2]]
        while centres.count < min(k, points.count) {
            var best = 0, bestD = -1.0
            for (i, p) in points.enumerated() {
                let d = centres.map { dist2(p, $0) }.min() ?? 0
                if d > bestD { bestD = d; best = i }
            }
            guard bestD > 4 else { break }  // fewer distinct colours than k
            centres.append(points[best])
        }
        var assign = [Int](repeating: 0, count: points.count)
        for _ in 0..<passes {
            for (i, p) in points.enumerated() {
                var best = 0, bestD = Double.infinity
                for (j, c) in centres.enumerated() { let d = dist2(p, c); if d < bestD { bestD = d; best = j } }
                assign[i] = best
            }
            var sums = [Lab](repeating: (0, 0, 0), count: centres.count)
            var counts = [Int](repeating: 0, count: centres.count)
            for (i, p) in points.enumerated() {
                let j = assign[i]
                sums[j] = (sums[j].l + p.l, sums[j].a + p.a, sums[j].b + p.b); counts[j] += 1
            }
            for j in centres.indices where counts[j] > 0 {
                let n = Double(counts[j])
                centres[j] = (sums[j].l / n, sums[j].a / n, sums[j].b / n)
            }
        }
        var counts = [Int](repeating: 0, count: centres.count)
        for j in assign { counts[j] += 1 }
        return centres.indices.filter { counts[$0] > 0 }.map { Cluster(centre: centres[$0], count: counts[$0]) }
    }

    static func dist2(_ x: Lab, _ y: Lab) -> Double {
        let dl = x.l - y.l, da = x.a - y.a, db = x.b - y.b
        return dl * dl + da * da + db * db
    }

    // sRGB (D65) ↔ CIE Lab.
    static func lab(_ c: RGB) -> Lab {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = lin(c.r), g = lin(c.g), b = lin(c.b)
        let x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
        let y = (0.2126 * r + 0.7152 * g + 0.0722 * b)
        let z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116.0 }
        let fx = f(x), fy = f(y), fz = f(z)
        return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }

    static func rgbFromLab(_ c: Lab) -> RGB {
        let fy = (c.l + 16) / 116, fx = fy + c.a / 500, fz = fy - c.b / 200
        func inv(_ t: Double) -> Double { let t3 = t * t * t; return t3 > 0.008856 ? t3 : (t - 16.0 / 116.0) / 7.787 }
        let x = inv(fx) * 0.95047, y = inv(fy), z = inv(fz) * 1.08883
        func gam(_ v: Double) -> Double {
            let s = v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
            return min(1, max(0, s))
        }
        return (gam(3.2406 * x - 1.5372 * y - 0.4986 * z),
                gam(-0.9689 * x + 1.8758 * y + 0.0415 * z),
                gam(0.0557 * x - 0.2040 * y + 1.0570 * z))
    }

    static func hex(_ c: RGB) -> String {
        func h(_ v: Double) -> String { String(format: "%02x", Int((v * 255).rounded())) }
        return "#" + h(c.r) + h(c.g) + h(c.b)
    }

    static func rgb(hex: String) -> RGB? {
        let s = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard s.count == 6, let n = UInt32(s, radix: 16) else { return nil }
        return (Double((n >> 16) & 0xff) / 255, Double((n >> 8) & 0xff) / 255, Double(n & 0xff) / 255)
    }

    // MARK: - Words

    /// The longest text kept per item; past this it's rarely useful for search.
    static let maxTextLength = 2000

    /// Lines of text Vision reads in the image, top to bottom, or nil when there are none.
    static func recognizeText(_ image: CGImage) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        let lines = (request.results ?? []).compactMap { obs -> String? in
            guard let best = obs.topCandidates(1).first, best.confidence >= 0.4 else { return nil }
            let line = best.string.trimmingCharacters(in: .whitespacesAndNewlines)
            return line.isEmpty ? nil : line
        }
        return cleanText(lines)
    }

    /// Joined lines with repeats dropped, capped at `maxTextLength`; nil when too short
    /// to be words (a stray letter in a photo).
    static func cleanText(_ lines: [String]) -> String? {
        var seen = Set<String>()
        let kept = lines.filter { seen.insert($0.lowercased()).inserted }
        var text = kept.joined(separator: "\n")
        if text.count > maxTextLength { text = String(text.prefix(maxTextLength)) }
        return text.filter(\.isLetter).count >= 3 ? text : nil
    }

    // MARK: - Decoding

    /// A copy no larger than `maxPixels` on its long side, upright.
    static func downscaled(_ data: Data, maxPixels: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    // MARK: - Cutout

    /// The picture's main subjects on a clear background, cropped to them, as PNG bytes
    /// (Vision's foreground mask, the same lift-out as Photos). nil when Vision finds no
    /// subject or the device can't run the request (some simulators).
    static func cutout(_ data: Data, maxPixels: Int = 2048) -> Data? {
        guard let image = downscaled(data, maxPixels: maxPixels) else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? handler.perform([request])) != nil,
              let mask = request.results?.first,
              let buffer = try? mask.generateMaskedImage(ofInstances: mask.allInstances, from: handler, croppedToInstancesExtent: true)
        else { return nil }
        let ci = CIImage(cvPixelBuffer: buffer)
        guard let cg = CIContext().createCGImage(ci, from: ci.extent) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, nil)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }
}

/// The colour names Senapso uses for colour tags, each with the swatch cards and the canvas
/// show for it. Pixel colours are named by the nearest of `prototypes`, so every colour tag
/// the background pass writes has a swatch. The first name in a row is the one written.
nonisolated enum ColourNames {
    static let table: [(names: [String], hex: String)] = [
        (["red"], "#e5484d"),
        (["coral"], "#e5664d"),
        (["orange"], "#f76b15"),
        (["amber", "gold"], "#ffc53d"),
        (["mustard"], "#d6a417"),
        (["yellow"], "#f5d90a"),
        (["lime"], "#bdee63"),
        (["green"], "#46a758"),
        (["sage"], "#8aa37b"),
        (["mint"], "#86ead4"),
        (["teal"], "#12a594"),
        (["cyan"], "#00a2c7"),
        (["blue"], "#3e63dd"),
        (["navy"], "#273e89"),
        (["slate", "slate-blue"], "#5a7596"),
        (["indigo", "iris"], "#5b5bd6"),
        (["purple", "violet"], "#8e4ec6"),
        (["mauve"], "#b58392"),
        (["magenta", "pink"], "#d6409f"),
        (["blush"], "#e093b6"),
        (["brown"], "#ad7f58"),
        (["tan", "beige"], "#c9aa7e"),
        (["cream", "ivory"], "#e9e2cf"),
        (["terracotta"], "#c4623d"),
        (["burgundy", "maroon"], "#8b2f3b"),
        (["olive"], "#6b6f30"),
        (["charcoal"], "#3b3a37"),
        (["gray", "grey", "neutral"], "#8d8d86"),
        (["white"], "#e8e8e6"),
        (["black"], "#1a1a17"),
    ]

    private static let byName: [String: String] = {
        var out: [String: String] = [:]
        for row in table { for n in row.names { out[n] = row.hex } }
        return out
    }()

    /// Typical colours for each name, used only to pick a name for a pixel colour (the
    /// swatches above are tints for cards and are too soft to match against). Every name
    /// here is a first name in `table`.
    static let prototypes: [(name: String, hex: String)] = [
        ("red", "#e02020"), ("red", "#ff0000"), ("red", "#b81d1d"), ("coral", "#ff7f50"),
        ("orange", "#ff8c00"), ("orange", "#f26b1d"), ("amber", "#ffbf00"), ("mustard", "#c9a227"),
        ("yellow", "#ffe135"), ("yellow", "#fff176"), ("lime", "#a4d65e"), ("lime", "#c6f000"),
        ("green", "#2e9e4f"), ("green", "#1f6f3a"), ("sage", "#9caf88"), ("mint", "#98e0c8"),
        ("teal", "#008080"), ("teal", "#14a39a"), ("cyan", "#00b7eb"), ("cyan", "#5ad1f0"), ("cyan", "#00ffff"),
        ("blue", "#2f6fde"), ("blue", "#0a84ff"), ("blue", "#0000ff"), ("navy", "#1f2f6b"), ("navy", "#000080"),
        ("slate", "#6b7f99"), ("indigo", "#4b3fbf"), ("purple", "#8e44ad"), ("purple", "#800080"),
        ("purple", "#b388eb"), ("mauve", "#b784a7"), ("magenta", "#e0218a"), ("magenta", "#ff4fa3"),
        ("blush", "#f4b6c2"), ("brown", "#7b4b2a"), ("brown", "#5a3a22"), ("tan", "#d2b48c"),
        ("terracotta", "#c65d3b"), ("burgundy", "#7d1d2e"), ("olive", "#6b6b2a"),
        ("white", "#ffffff"), ("white", "#e6e6e6"), ("cream", "#f3ead3"), ("gray", "#9a9a9a"),
        ("gray", "#6e6e6e"), ("gray", "#c4c4c4"), ("charcoal", "#3a3a3a"), ("black", "#0a0a0a"),
    ]

    private static let anchors: [(name: String, lab: ImageInsights.Lab)] = prototypes.compactMap { p in
        ImageInsights.rgb(hex: p.hex).map { (p.name, ImageInsights.lab($0)) }
    }

    static func hex(for name: String) -> String? { byName[name.lowercased()] }

    /// The name whose typical colour is closest (CIE94 colour difference).
    static func nearest(toLab c: ImageInsights.Lab) -> String {
        anchors.min { deltaE94(c, $0.lab) < deltaE94(c, $1.lab) }?.name ?? "gray"
    }

    /// Squared CIE94 difference of `c` from `ref`.
    static func deltaE94(_ c: ImageInsights.Lab, _ ref: ImageInsights.Lab) -> Double {
        let c1 = (ref.a * ref.a + ref.b * ref.b).squareRoot(), c2 = (c.a * c.a + c.b * c.b).squareRoot()
        let dl = ref.l - c.l, dc = c1 - c2, da = ref.a - c.a, db = ref.b - c.b
        let dh2 = max(0, da * da + db * db - dc * dc)
        let sc = 1 + 0.045 * c1, sh = 1 + 0.015 * c1
        return dl * dl + (dc / sc) * (dc / sc) + dh2 / (sh * sh)
    }
}
