import Foundation
import FoundationModels
import SwiftData

/// Sum up a folder or view ("Senapso next to Finder" idea 6, Dec 6 2026; Apple apps only):
/// three short lines on what a set of saves holds: its main kinds and subjects, its colours,
/// and the odd one out. Rules count the facts over every save in the set (never a guess);
/// Apple's on-device model words them. Where the model isn't available, the rules' own
/// three lines show. Runs only when asked, never on import.
nonisolated enum SetSumUpRules {

    /// What the rules read from one save.
    struct Input: Sendable {
        let slug: String
        let title: String
        let kind: String
        let tags: [ItemTag]
        let addedAt: Date
    }

    struct Count: Sendable, Equatable {
        let name: String
        let count: Int
    }

    struct Odd: Sendable, Equatable {
        let slug: String
        let title: String
        /// Why it stands apart, in plain words ("the only Music save", "about baking and bread").
        let reason: String
    }

    struct Facts: Sendable, Equatable {
        var total = 0
        /// The biggest kinds, biggest first (at most 3).
        var kinds: [Count] = []
        /// The tags most saves share outside colour, format and why-saved (at most 6).
        var subjects: [Count] = []
        /// The colours most saves hold (at most 3).
        var colours: [Count] = []
        var odd: Odd?
    }

    /// Tag categories that say what a save is about.
    static let subjectCategories: Set<String> = ["subject", "domain", "style", "tool", "location", "mood"]
    /// Fewer saves than this: no odd one out (too few to say what is usual).
    static let oddMinimum = 6

    static func facts(_ saves: [Input]) -> Facts {
        var f = Facts()
        f.total = saves.count
        guard !saves.isEmpty else { return f }

        var kinds: [String: Int] = [:]
        var subjects: [String: Int] = [:]
        var colours: [String: Int] = [:]
        var named: [String: [String]] = [:]   // slug → its subject tags, strongest first
        for s in saves {
            kinds[TimeGridLayout.kindName(s.kind), default: 0] += 1
            var seen = Set<String>(), seenColour = Set<String>()
            var mine: [String] = []
            // strongest first; equal weights keep the file's order
            let ordered = s.tags.enumerated().sorted {
                $0.element.weight != $1.element.weight ? $0.element.weight > $1.element.weight : $0.offset < $1.offset
            }.map(\.element)
            for t in ordered {
                let name = t.name.lowercased().trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { continue }
                if t.category == "color" {
                    if seenColour.insert(name).inserted { colours[name, default: 0] += 1 }
                } else if subjectCategories.contains(t.category), seen.insert(name).inserted {
                    subjects[name, default: 0] += 1
                    mine.append(name)
                }
            }
            named[s.slug] = mine
        }
        f.kinds = top(kinds, 3)
        f.subjects = top(subjects.filter { $0.value > 1 }, 6)
        f.colours = top(colours, 3)

        // The odd one out: the save whose subjects the rest share least (a kind of its own
        // counts first). Ties go to the newest save.
        guard saves.count >= oddMinimum else { return f }
        let n = Double(saves.count)
        var best: (score: Double, save: Input, reason: String)?
        for s in saves {
            let kind = TimeGridLayout.kindName(s.kind)
            let mine = named[s.slug] ?? []
            let score: Double
            let reason: String
            if kinds[kind] == 1 {
                score = -1
                reason = "the only \(kind) save" + (mine.isEmpty ? "" : ", about " + list(Array(mine.prefix(2))))
            } else {
                guard mine.count >= 3 else { continue }   // too few tags to judge
                score = mine.prefix(6).reduce(0.0) { $0 + Double(subjects[$1] ?? 0) / n } / Double(min(6, mine.count))
                reason = "about " + list(Array(mine.prefix(2)))
            }
            if let b = best, score > b.score || (score == b.score && s.addedAt <= b.save.addedAt) { continue }
            best = (score, s, reason)
        }
        if let b = best {
            f.odd = Odd(slug: b.save.slug, title: shortTitle(b.save.title, slug: b.save.slug), reason: b.reason)
        }
        return f
    }

    /// The facts as plain text for the on-device model.
    static func prompt(_ f: Facts) -> String {
        var out = ["\(f.total) saves."]
        if !f.kinds.isEmpty { out.append("Kinds: " + f.kinds.map { "\($0.name) \(percent($0.count, f.total))" }.joined(separator: ", ") + ".") }
        if !f.subjects.isEmpty { out.append("Subjects: " + f.subjects.map(\.name).joined(separator: ", ") + ".") }
        out.append(f.colours.isEmpty ? "Colours: none read yet."
                   : "Colours: " + f.colours.map { "\($0.name) \(percent($0.count, f.total))" }.joined(separator: ", ") + ".")
        if let o = f.odd { out.append("Odd one out: \"\(o.title)\", \(o.reason).") }
        return out.joined(separator: " ")
    }

    /// The three lines the rules write themselves (no model on this device, or it failed).
    static func plainLines(_ f: Facts) -> [String] {
        guard f.total > 0 else { return ["Nothing here yet."] }
        var lines: [String] = []
        let kinds = f.kinds.map { "\($0.name) (\(percent($0.count, f.total)))" }
        let mostly = f.kinds.first.map { $0.count * 2 > f.total } ?? false
        var first = (mostly ? "Mostly " : "") + list(kinds)
        if !f.subjects.isEmpty { first += ", about " + list(Array(f.subjects.prefix(3).map(\.name))) }
        lines.append(first + ".")
        lines.append(f.colours.isEmpty ? "No colours read yet."
                     : "Colours: " + list(f.colours.map { "\($0.name) (\(percent($0.count, f.total)))" }) + ".")
        if let o = f.odd { lines.append("Odd one out: \(o.title), \(o.reason).") }
        return lines
    }

    static func percent(_ count: Int, _ total: Int) -> String {
        guard total > 0 else { return "0%" }
        let p = Double(count) * 100 / Double(total)
        return p < 1 ? "<1%" : "\(Int(p.rounded()))%"
    }

    private static func top(_ counts: [String: Int], _ n: Int) -> [Count] {
        counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(n).map { Count(name: $0.key, count: $0.value) }
    }

    private static func list(_ parts: [String]) -> String {
        switch parts.count {
        case 0: return ""
        case 1: return parts[0]
        default: return parts.dropLast().joined(separator: ", ") + " and " + parts.last!
        }
    }

    private static func shortTitle(_ title: String, slug: String) -> String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let s = t.isEmpty ? slug : t
        return s.count > 60 ? String(s.prefix(59)) + "…" : s
    }
}

/// Runs a sum-up: reads the saves on a background context, counts, then asks the model.
nonisolated enum SetSumUpRunner {

    /// Whether this device can word the lines with Apple's on-device model.
    @MainActor static var modelReady: Bool { SystemLanguageModel.default.isAvailable }

    /// `slugs`: only these saves (a saved view); `ids`: only these item ids, lowercased
    /// (the saves in the added folders, or in one folder). nil = no limit.
    static func run(container: ModelContainer, slugs: Set<String>?, ids: Set<String>?, useModel: Bool) async -> String {
        let saves = await Task.detached(priority: .userInitiated) { read(container: container, slugs: slugs, ids: ids) }.value
        let f = SetSumUpRules.facts(saves)
        if useModel, f.total > 0, let r = try? await EnrichmentRunner.sumUpSet(SetSumUpRules.prompt(f)),
           !r.holds.isEmpty, !r.colours.isEmpty {
            return ([r.holds, r.colours] + (f.odd != nil && !r.oddOneOut.isEmpty ? [r.oddOneOut] : [])).joined(separator: "\n")
        }
        return SetSumUpRules.plainLines(f).joined(separator: "\n")
    }

    private static func read(container: ModelContainer, slugs: Set<String>?, ids: Set<String>?) -> [SetSumUpRules.Input] {
        let ctx = ModelContext(container)
        var d = FetchDescriptor<Item>()
        d.propertiesToFetch = [\.id, \.slug, \.title, \.kind, \.tagsJSON, \.addedAt]
        let all = (try? ctx.fetch(d)) ?? []
        var out: [SetSumUpRules.Input] = []
        out.reserveCapacity(all.count)
        for item in all {
            if let slugs, !slugs.contains(item.slug) { continue }
            if let ids, !ids.contains(item.id.uuidString.lowercased()) { continue }
            out.append(.init(slug: item.slug, title: item.title, kind: item.kind,
                             tags: ItemTag.decode(item.tagsJSON), addedAt: item.addedAt))
        }
        return out
    }
}
