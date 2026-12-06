import CoreGraphics
import Foundation
import ImageIO
import Vision

/// A picture's fingerprint for "More like this" and the copies list (Dec 6 2026, Apple
/// apps make it, every app reads it). Apple Vision's image feature print (768 numbers,
/// revision 2) of the cover, kept as signed bytes: `v2:` + base64, about 1 KB. Kept in the
/// item's file as `look`, so the web compares the same fingerprints. Pure compute with no
/// SwiftData, so it runs off the main thread; `LookAlikePass` feeds it.
///
/// Measured on Arjun's library (4,424 covers, Mac, Dec 6 2026): about 15 ms a picture; the
/// signed bytes keep 97% of each picture's ten closest matches and move a likeness by at
/// most 0.008.
nonisolated enum LookPrint {
    /// Bump to read every cover again (`Item.lookVersion`).
    static let version = Item.currentLookVersion
    /// The text in front of the bytes: Vision's revision. Fingerprints of different
    /// revisions can't be compared, so others are dropped when read.
    static let prefix = Item.lookPrefix
    static let length = 768

    /// The fingerprint of an encoded picture, or nil when it doesn't decode.
    static func make(_ data: Data) -> String? {
        guard let image = ImageInsights.downscaled(data, maxPixels: 512) else { return nil }
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = VNGenerateImageFeaturePrintRequestRevision2
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? handler.perform([request])) != nil, let print = request.results?.first,
              print.elementCount == length else { return nil }
        var values = [Float](repeating: 0, count: length)
        print.data.withUnsafeBytes { raw in
            for i in 0..<length {
                values[i] = print.elementType == .double
                    ? Float(raw.loadUnaligned(fromByteOffset: i * 8, as: Double.self))
                    : raw.loadUnaligned(fromByteOffset: i * 4, as: Float.self)
            }
        }
        return encode(values)
    }

    /// Floats → `v2:` + base64 of signed bytes, scaled so the largest is ±127.
    static func encode(_ values: [Float]) -> String? {
        let top = values.map(abs).max() ?? 0
        guard top > 0, top.isFinite else { return nil }
        let bytes = values.map { UInt8(bitPattern: Int8(max(-127, min(127, ($0 / top * 127).rounded())))) }
        return prefix + Data(bytes).base64EncodedString()
    }

    static func isCurrent(_ text: String) -> Bool {
        text.hasPrefix(prefix) && text.count > prefix.count
    }

    /// The fingerprint as unit-length floats, ready for a dot product; nil when it isn't one.
    static func decode(_ text: String) -> [Float]? {
        guard isCurrent(text), let data = Data(base64Encoded: String(text.dropFirst(prefix.count))),
              data.count == length else { return nil }
        var v = data.map { Float(Int8(bitPattern: $0)) }
        let norm = v.reduce(0) { $0 + $1 * $1 }.squareRoot()
        guard norm > 0 else { return nil }
        for i in v.indices { v[i] /= norm }
        return v
    }

    /// How alike two fingerprints are, 1 = the same picture (cosine of unit vectors).
    static func likeness(_ a: [Float], _ b: [Float]) -> Float {
        var s: Float = 0
        for i in 0..<min(a.count, b.count) { s += a[i] * b[i] }
        return s
    }
}
