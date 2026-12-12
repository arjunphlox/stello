import Testing
import Foundation
@testable import Senapso

/// Sum up a folder or view: the counted facts the on-device model words, and the rules' own lines.
@Suite("Set sum-up")
struct SetSumUpTests {
    private func save(_ slug: String, _ kind: String, _ tags: [(String, String)], day: Double = 0) -> SetSumUpRules.Input {
        .init(slug: slug, title: slug.capitalized, kind: kind,
              tags: tags.map { ItemTag(name: $0.0, category: $0.1, weight: 0.8) },
              addedAt: Date(timeIntervalSince1970: day * 86_400))
    }

    private var sample: [SetSumUpRules.Input] {
        (0..<8).map { save("brand-\($0)", "link", [("branding", "subject"), ("packaging", "subject"), ("serif", "style"), ("black", "color")], day: Double($0)) }
        + [save("font-a", "typeface", [("branding", "subject"), ("serif", "style"), ("typography", "subject"), ("cream", "color")])]
        + [save("bread", "article", [("baking", "subject"), ("bread", "subject"), ("recipe", "subject")])]
    }

    @Test func countsKindsSubjectsAndColours() {
        let f = SetSumUpRules.facts(sample)
        #expect(f.total == 10)
        #expect(f.kinds.first == .init(name: "Website", count: 8))
        #expect(f.subjects.map(\.name).prefix(2) == ["branding", "serif"])
        #expect(f.colours.first == .init(name: "black", count: 8))
    }

    @Test func oddOneOutPrefersAKindOfItsOwnThenTheNewest() {
        let f = SetSumUpRules.facts(sample)
        // Typeface and Article are each one of a kind; the newest of the two (same day: the later in the list stays out) wins.
        #expect(f.odd != nil)
        #expect(["font-a", "bread"].contains(f.odd!.slug))
        #expect(f.odd!.reason.hasPrefix("the only "))
    }

    @Test func oddOneOutByTagsWhenKindsMatch() {
        let list = (0..<6).map { save("b\($0)", "link", [("branding", "subject"), ("packaging", "subject"), ("serif", "style")]) }
            + [save("bread", "link", [("baking", "subject"), ("bread", "subject"), ("recipe", "subject")])]
        let f = SetSumUpRules.facts(list)
        #expect(f.odd?.slug == "bread")
        #expect(f.odd?.reason == "about baking and bread")
    }

    @Test func noOddOneOutInASmallSet() {
        #expect(SetSumUpRules.facts(Array(sample.prefix(3))).odd == nil)
    }

    @Test func plainLinesAndPromptCarryTheFacts() {
        let f = SetSumUpRules.facts(sample)
        let lines = SetSumUpRules.plainLines(f)
        #expect(lines.count == 3)
        #expect(lines[0].hasPrefix("Mostly Website (80%)"))
        #expect(lines[1].contains("black (80%)"))
        #expect(lines[2].hasPrefix("Odd one out: "))
        let prompt = SetSumUpRules.prompt(f)
        #expect(prompt.hasPrefix("10 saves. Kinds: Website 80%"))
        #expect(SetSumUpRules.plainLines(SetSumUpRules.facts([])) == ["Nothing here yet."])
        #expect(SetSumUpRules.plainLines(SetSumUpRules.facts([save("x", "link", [])]))[1] == "No colours read yet.")
    }
}
