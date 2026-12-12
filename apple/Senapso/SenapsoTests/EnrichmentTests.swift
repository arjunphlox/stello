import Testing
import Foundation
import SwiftData
@testable import Senapso

@Suite("EnrichmentService")
struct EnrichmentServiceTests {

    @Test("Vision-tag merge skips duplicate names")
    func visionTagMergeNoDuplicates() throws {
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)

        let item = Item(title: "Test", enrichmentStatus: "text_done")
        context.insert(item)
        item.tags = [ItemTag(name: "minimalist", category: "style", weight: 0.65, source: "rule")]

        let result = EnrichmentResult(
            visionTags: [
                VisionTagSpec(name: "minimalist", category: "style", weight: 0.8),
                VisionTagSpec(name: "teal", category: "color", weight: 0.85),
            ],
            snippets: [],
            whySavedSuggestions: []
        )

        try EnrichmentService.apply(result, to: item, context: context)

        let tags = item.tags
        let minimalistTags = tags.filter { $0.name.lowercased() == "minimalist" }
        #expect(minimalistTags.count == 1)
        #expect(minimalistTags.first?.source == "rule")
        #expect(tags.contains { $0.name == "teal" && $0.source == "ai" })
        #expect(item.enrichmentStatus == "candidates_done")
    }

    @Test("Snippets become Snippet(source: ai)")
    func snippetsSourceAI() throws {
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Test", enrichmentStatus: "text_done")
        context.insert(item)

        let result = EnrichmentResult(
            visionTags: [],
            snippets: ["A notable quote from the page."],
            whySavedSuggestions: []
        )
        try EnrichmentService.apply(result, to: item, context: context)

        let snippets = try context.fetch(FetchDescriptor<Snippet>())
        #expect(snippets.count == 1)
        #expect(snippets[0].source == "ai")
        #expect(snippets[0].text == "A notable quote from the page.")
    }

    @Test("A user-run Enrich replaces AI snippets and keeps the user's own")
    func enrichReplacesAISnippets() throws {
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Test", enrichmentStatus: "text_done")
        context.insert(item)
        for (text, source) in [("You must be signed in to star a repository", "ai"), ("My own note", "manual")] {
            let snippet = Snippet(text: text, source: source)
            context.insert(snippet)
            snippet.item = item
        }
        try context.save()

        // Auto enrichment adds; it never removes.
        try EnrichmentService.apply(
            EnrichmentResult(visionTags: [], snippets: ["Fresh one"], whySavedSuggestions: []),
            to: item, context: context
        )
        #expect(try context.fetch(FetchDescriptor<Snippet>()).count == 3)

        // A user-run Enrich with new snippets swaps out the AI ones only.
        try EnrichmentService.apply(
            EnrichmentResult(visionTags: [], snippets: ["A fast alternative to find"], whySavedSuggestions: []),
            to: item, context: context, replaceAISnippets: true
        )
        let texts = Set(try context.fetch(FetchDescriptor<Snippet>()).map(\.text))
        #expect(texts == ["My own note", "A fast alternative to find"])

        // No new snippets: nothing is dropped.
        try EnrichmentService.apply(
            EnrichmentResult(visionTags: [], snippets: [], whySavedSuggestions: []),
            to: item, context: context, replaceAISnippets: true
        )
        #expect(try context.fetch(FetchDescriptor<Snippet>()).count == 2)
    }

    @Test("whySaved suggestion adds intent tag at weight 0.9")
    func whySavedAddsIntentTag() throws {
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(
            title: "Test",
            enrichmentStatus: "candidates_done",
            whySavedSuggestionsJSON: EnrichmentService.encodeWhySavedSuggestions(["layout-reference"])
        )
        context.insert(item)

        try EnrichmentService.addIntentTag(name: "layout-reference", to: item, context: context)

        let tags = item.tags
        let intent = tags.first { $0.category == "intent" }
        #expect(intent?.name == "layout-reference")
        #expect(intent?.weight == 0.9)
        #expect(EnrichmentService.decodeWhySavedSuggestions(from: item.whySavedSuggestionsJSON).isEmpty)
    }

    @Test("enrichmentStatus transitions text_done → vision_done → candidates_done")
    func statusTransitions() throws {
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Test", enrichmentStatus: "text_done")
        context.insert(item)

        let result = MockEnricher.defaultResult
        try EnrichmentService.apply(result, to: item, context: context)
        #expect(item.enrichmentStatus == "candidates_done")
        #expect(item.analyzedAt != nil)
    }

    @Test("Unavailable enricher marks candidates_done without AI output")
    func unavailableEnricherNoOp() async throws {
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Offline", enrichmentStatus: "text_done")
        context.insert(item)
        try context.save()

        let enricher = MockEnricher(isAvailable: false)
        await EnrichmentService.enrich(item: item, context: context, enricher: enricher)

        #expect(item.enrichmentStatus == "candidates_done")
        #expect(item.tags.isEmpty)
        #expect((item.snippets ?? []).isEmpty)
    }

    @Test("MockEnricher full pipeline via coordinator")
    func mockEnricherPipeline() async throws {
        let container = try SenapsoStore.makeInMemoryContainer()
        let context = ModelContext(container)
        let item = Item(title: "Swift UI patterns", summary: "Layout notes", enrichmentStatus: "text_done")
        context.insert(item)
        try context.save()

        let coordinator = await EnrichmentCoordinator(
            primary: MockEnricher(),
            fallback: RuleBasedFallbackEnricher()
        )
        await coordinator.enrichItem(item, context: context)

        #expect(item.enrichmentStatus == "candidates_done")
        #expect(item.tags.contains { $0.source == "ai" })
        #expect((item.snippets ?? []).contains { $0.source == "ai" })
        #expect(!EnrichmentService.decodeWhySavedSuggestions(from: item.whySavedSuggestionsJSON).isEmpty)
    }
}

@Suite("EnrichmentNormalize")
struct EnrichmentNormalizeTests {

    @Test("weight clamps and rounds to two decimals")
    func weightClampRound() {
        #expect(EnrichmentNormalize.weight(1.5) == 1.0)
        #expect(EnrichmentNormalize.weight(-0.2) == 0.0)
        #expect(EnrichmentNormalize.weight(0.856) == 0.86)
    }

    @Test("tag lowercases and trims")
    func tagNormalize() {
        #expect(EnrichmentNormalize.tag("  Teal  ") == "teal")
    }

    @Test("tag drops a score the model wrote into the name")
    func tagDropsScore() {
        #expect(EnrichmentNormalize.tag("typography-0.9") == "typography")
        #expect(EnrichmentNormalize.tag("Playful 0.8") == "playful")
        #expect(EnrichmentNormalize.tag("calm: .7") == "calm")
        #expect(EnrichmentNormalize.tag("bold (0.65)") == "bold")
        #expect(EnrichmentNormalize.tag("hand-drawn-1.0") == "hand-drawn")
        #expect(EnrichmentNormalize.tag("3d") == "3d")
        #expect(EnrichmentNormalize.tag("web3") == "web3")
        #expect(EnrichmentNormalize.tag("hand-drawn") == "hand-drawn")
    }

    @Test("snippet strips quotes and ellipses")
    func snippetNormalize() {
        let s = EnrichmentNormalize.snippet("\"A complete thought...\"")
        #expect(s == "A complete thought")
    }

    @Test("snippet rejects a full JSON schema-echo")
    func snippetRejectsSchemaEcho() {
        let raw = #"{"type": "object", "description": "The most quotable, self-contained…", "snippets": []}"#
        #expect(EnrichmentNormalize.snippet(raw) == "")
    }

    @Test("snippet rejects a bare brace schema-echo")
    func snippetRejectsBareBrace() {
        #expect(EnrichmentNormalize.snippet("{") == "")
    }

    @Test("snippet keeps a legit 8px-grid style quote")
    func snippetKeepsLegitQuote() {
        let raw = "An 8px grid isn't about pixels, it's about removing a hundred tiny decisions " +
            "so the team argues about the right things."
        #expect(EnrichmentNormalize.snippet(raw) == raw)
    }

    @Test("reason kebab-cases and caps segments")
    func reasonNormalize() {
        #expect(EnrichmentNormalize.reason("Layout Reference!") == "layout-reference")
        #expect(EnrichmentNormalize.reason("one two three four five") == "one-two-three-four")
    }
}

@Suite("Vision tag mapping")
struct VisionTagMappingTests {

    @Test("mapVisionTags assigns categories from VisionTags buckets")
    func mapVisionTags() {
        let tags = VisionTags(
            style: [WeightedTag(tag: "minimalist", weight: 0.7)],
            mood: [WeightedTag(tag: "Calm", weight: 0.6)]
        )
        let specs = FoundationModelsEnricher.mapVisionTags(tags.normalized())
        #expect(specs.count == 2)
        #expect(!specs.contains { $0.category == "color" })
        #expect(specs.contains { $0.name == "minimalist" && $0.category == "style" })
        #expect(specs.contains { $0.name == "calm" && $0.category == "mood" })
    }

    @Test("Scores inside tag names come out clean; a bare score is dropped")
    func scoreSuffixedTags() {
        let tags = VisionTags(
            style: [WeightedTag(tag: "typography-0.9", weight: 0.9), WeightedTag(tag: "0.5", weight: 0.5)],
            mood: [WeightedTag(tag: "playful-0.8", weight: 0.8)]
        )
        let specs = FoundationModelsEnricher.mapVisionTags(tags.normalized())
        #expect(specs.map(\.name) == ["typography", "playful"])
    }
}

@Suite("Enrich: page text for the text jobs")
struct EnrichPageTextTests {

    @Test("A title alone is not page text (no made-up quotes)")
    func titleOnly() {
        #expect(FoundationModelsEnricher.pageText(title: "Instagram", summary: nil, extractedText: nil) == nil)
        #expect(FoundationModelsEnricher.pageText(title: "Instagram", summary: "", extractedText: "  ") == nil)
    }

    @Test("A few words are not page text")
    func tooShort() {
        #expect(FoundationModelsEnricher.pageText(title: "Post", summary: "Nice view", extractedText: "so good") == nil)
    }

    @Test("Real page text is used, extracted text first")
    func realText() {
        let body = "Grids remove a hundred tiny decisions so the team can argue about the things that matter most."
        #expect(FoundationModelsEnricher.pageText(title: "Grids", summary: nil, extractedText: body) == body)
        #expect(FoundationModelsEnricher.pageText(title: "Grids", summary: body, extractedText: nil) == "Grids\n\n\(body)")
    }
}

@Suite("RuleBasedFallbackEnricher")
struct FallbackEnricherTests {

    @Test("Returns empty enrichment result")
    func emptyResult() async throws {
        let enricher = RuleBasedFallbackEnricher()
        #expect(enricher.isAvailable)
        let result = try await enricher.enrich(
            title: "Test",
            summary: "Summary",
            domain: "example.com",
            coverImageData: nil
        )
        #expect(result.visionTags.isEmpty)
        #expect(result.snippets.isEmpty)
        #expect(result.whySavedSuggestions.isEmpty)
    }
}
