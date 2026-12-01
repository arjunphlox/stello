import Foundation
import FoundationModels

/// "Try" words under the search box: Apple's on-device model suggests related words for
/// what you typed, and only words that find something in your library are shown. Nothing
/// changes in the results until you tap one. Offline; needs Apple Intelligence on.
@MainActor
enum SearchSuggestions {
    static let maxShown = 6

    static func words(for raw: String, items: [Item]) async -> [(word: String, count: Int)] {
        let query = SearchQuery.parse(raw)
        guard query.words.joined().count >= 3, SystemLanguageModel.default.isAvailable else { return [] }
        guard let suggested = try? await EnrichmentRunner.suggestSearchWords(
            for: query.words.joined(separator: " ")
        ), !Task.isCancelled else { return [] }

        let words = clean(suggested, excluding: Set(query.words))
        guard !words.isEmpty else { return [] }
        // Blobs are cached per item (search already built them); counting runs off the main thread.
        let blobs = items.filter { query.matchesTime($0.addedAt) }.map(ItemSearchBlob.build(for:))
        let counts = await Task.detached(priority: .userInitiated) {
            words.map { w in blobs.reduce(0) { $0 + ($1.contains(w) ? 1 : 0) } }
        }.value
        // A word in a fifth of the library narrows nothing.
        let ceiling = max(20, items.count / 5)
        return zip(words, counts)
            .filter { $0.1 > 0 && $0.1 <= ceiling }
            .prefix(maxShown)
            .map { (word: $0.0, count: $0.1) }
    }

    private nonisolated static let skip: Set<String> = [
        "the", "and", "for", "with", "that", "this", "from", "design", "style", "visual",
        "inspiration", "aesthetic", "pattern", "colour", "color", "image", "layout", "text",
    ]

    /// Single lowercase words, phrases split, no repeats, nothing already typed.
    nonisolated static func clean(_ raw: [String], excluding typed: Set<String>) -> [String] {
        var seen = typed
        var out: [String] = []
        for entry in raw {
            for part in entry.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "-" }) {
                let w = String(part).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
                guard w.count >= 3, !skip.contains(w), seen.insert(w).inserted else { continue }
                out.append(w)
            }
        }
        return out
    }
}
