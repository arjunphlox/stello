import Foundation

/// Stateless filter applied to a flat item array. Extracted for testability.
enum ItemFilter {
    static func apply(
        _ items: [Item],
        searchText: String,
        selectedTagNames: Set<String>,
        selectedWeekKey: String? = nil,
        needsReviewOnly: Bool = false,
        meaningHits: Set<UUID> = [],
        now: Date = .now
    ) -> [Item] {
        var result = items

        // Words: every word appears in the item's text. Meaning: the on-device
        // fingerprints (`MeaningStore.search`) found it close to the words. A time
        // phrase ("from March", "last week") narrows both by the date saved.
        let query = SearchQuery.parse(searchText)
        if !query.isEmpty {
            result = result.filter { item in
                guard query.matchesTime(item.addedAt, now: now) else { return false }
                if query.words.isEmpty { return true }
                return meaningHits.contains(item.id) || query.matchesWords(ItemSearchBlob.build(for: item))
            }
        }

        if !selectedTagNames.isEmpty {
            result = result.filter { item in
                let tags = item.tags
                return selectedTagNames.allSatisfy { name in tags.contains { $0.name == name } }
            }
        }

        if let selectedWeekKey {
            result = result.filter { WeekGroup.isoWeekKey(for: $0.addedAt) == selectedWeekKey }
        }

        if needsReviewOnly {
            result = result.filter { AwaitingReviewFilter.isEligible($0) }
        }

        return result
    }
}
