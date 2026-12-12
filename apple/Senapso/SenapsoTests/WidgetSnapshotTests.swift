import Testing
import Foundation
@testable import Senapso

@Suite("Widget: pictures from a view + cache")
struct WidgetSnapshotTests {
    private let slugs = (0..<200).map { "save-\($0)" }

    @Test("All's daily mix: the same all day, a new mix the next day, never more than the limit")
    func dailyMix() {
        let a = WidgetPictures.dailyMix(slugs, day: "2026-12-01", limit: 40)
        #expect(a.count == 40)
        #expect(Set(a).count == 40)
        #expect(a == WidgetPictures.dailyMix(slugs, day: "2026-12-01", limit: 40))
        #expect(a != WidgetPictures.dailyMix(slugs, day: "2026-12-02", limit: 40))
        // It wanders the library, not just the newest saves.
        #expect(a.contains { Int($0.dropFirst(5))! >= 100 })
    }

    @Test("A small view keeps every picture, shuffled the same way for the same seed")
    func smallView() {
        let few = ["a", "b", "c"]
        let mix = WidgetPictures.dailyMix(few, day: "2026-12-01", limit: 40)
        #expect(Set(mix) == Set(few))
        #expect(mix == WidgetPictures.shuffled(few, seed: "2026-12-01"))
    }

    @Test("One step per interval, the arrow adds one, it wraps round")
    func stepping() {
        let t = Date(timeIntervalSince1970: 600)   // step 10 at 60 s
        #expect(WidgetPictures.index(at: t, count: 4, flips: 0, seconds: 60) == 2)
        #expect(WidgetPictures.index(at: t.addingTimeInterval(59), count: 4, flips: 0, seconds: 60) == 2)
        #expect(WidgetPictures.index(at: t.addingTimeInterval(60), count: 4, flips: 0, seconds: 60) == 3)
        #expect(WidgetPictures.index(at: t, count: 4, flips: 1, seconds: 60) == 3)
        #expect(WidgetPictures.index(at: t, count: 4, flips: 0, seconds: 300) == 2)
        #expect(WidgetPictures.index(at: t, count: 0, flips: 3) == 0)
    }

    @Test("Widget links round-trip, other links are not ours")
    func links() {
        #expect(WidgetCache.parse(WidgetCache.itemLink("hello-world-1a2b")) == .item("hello-world-1a2b"))
        #expect(WidgetCache.parse(URL(string: "file:///tmp/a.md")!) == nil)
        #expect(WidgetCache.parse(URL(string: AppIdentity.urlScheme + "://item/")!) == nil)
        #expect(WidgetCache.parse(URL(string: AppIdentity.urlScheme + "://canvas/library")!) == nil)
    }

    @Test("The cache is plain JSON that reads back the same")
    func snapshotRoundTrip() throws {
        let snap = WidgetSnapshot(
            generatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            views: [.init(id: WidgetCache.allViewID, name: "All",
                          pictures: [.init(slug: "a", title: "A", thumb: "a-1.jpg", aspect: 1.5)], total: 7934),
                    .init(id: "library", name: "Library canvas", pictures: [], total: 0)])
        let data = try WidgetCache.encoder.encode(snap)
        #expect(String(decoding: data, as: UTF8.self).contains("\"views\""))
        #expect(try WidgetCache.decoder.decode(WidgetSnapshot.self, from: data) == snap)
    }
}
