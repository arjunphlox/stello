import Foundation

/// Stateless filter applied to a flat item array. Extracted for testability.
enum ItemFilter {
    static func apply(
        _ items: [Item],
        searchText: String,
        selectedTagNames: Set<String>,
        selectedWeekKey: String? = nil,
        needsReviewOnly: Bool = false,
        colour: String? = nil,
        onlyIDs: Set<UUID>? = nil,
        now: Date = .now
    ) -> [Item] {
        var result = items

        // A search that is a colour ("#3b5bdb", "#fc0") looks for it in the covers
        // (ColourMatch), like a colour picked in the detail view.
        let searchColour = ColourMatch.normalized(searchText)
        if let hex = colour ?? searchColour, let lab = ColourMatch.lab(hex) {
            result = result.filter { ColourMatch.holds($0.palette, lab) }
        }
        if let onlyIDs {
            result = result.filter { onlyIDs.contains($0.id) }
        }

        // Every word appears somewhere in the item's text, in any order. A time
        // phrase ("from March", "last week") narrows by the date saved.
        let query = SearchQuery.parse(searchColour == nil ? searchText : "")
        if !query.isEmpty {
            result = result.filter { item in
                guard query.matchesTime(item.addedAt, now: now) else { return false }
                if query.words.isEmpty { return true }
                return query.matchesWords(ItemSearchBlob.build(for: item))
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
