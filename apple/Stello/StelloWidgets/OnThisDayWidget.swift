import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Timeline

struct OnThisDayEntry: TimelineEntry {
    let date: Date
    /// nil: the app hasn't picked for this day yet (open Stello once).
    let day: WidgetSnapshot.Day?
    /// How many times the arrow was pressed today.
    let flips: Int
}

struct OnThisDayProvider: TimelineProvider {
    func placeholder(in context: Context) -> OnThisDayEntry {
        OnThisDayEntry(date: .now, day: .init(entries: [], near: false), flips: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (OnThisDayEntry) -> Void) {
        let snap = WidgetCache.read()
        completion(entry(for: .now, snap: snap))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<OnThisDayEntry>) -> Void) {
        let snap = WidgetCache.read()
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        var entries = [entry(for: .now, snap: snap)]
        // One entry per midnight for the days the app already picked, so the widget turns
        // over while the app stays closed.
        for offset in 1...WidgetCache.daysAhead {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            guard snap?.days[WidgetCache.dayKey(day)] != nil else { break }
            entries.append(entry(for: day, snap: snap))
        }
        let next = cal.date(byAdding: .day, value: entries.count, to: today) ?? today.addingTimeInterval(86_400)
        completion(Timeline(entries: entries, policy: .after(next)))
    }

    private func entry(for date: Date, snap: WidgetSnapshot?) -> OnThisDayEntry {
        let key = WidgetCache.dayKey(date)
        return OnThisDayEntry(date: date, day: snap?.days[key], flips: OnThisDayFlips.count(for: key))
    }
}

/// The arrow's presses, kept per day so a new day starts from its first save.
enum OnThisDayFlips {
    private static let key = "widget.onThisDay.flips"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetCache.groupID) }

    static func count(for day: String) -> Int {
        guard let raw = defaults?.string(forKey: key) else { return 0 }
        let parts = raw.split(separator: "|")
        guard parts.count == 2, String(parts[0]) == day else { return 0 }
        return Int(parts[1]) ?? 0
    }

    static func bump() {
        let day = WidgetCache.dayKey(.now)
        defaults?.set("\(day)|\(count(for: day) + 1)", forKey: key)
    }
}

/// The widget's arrow: the next saves from this day, without opening the app.
struct NextOnThisDayIntent: AppIntent {
    static let title: LocalizedStringResource = "Next save from this day"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        OnThisDayFlips.bump()
        return .result()
    }
}

// MARK: - Widget

struct OnThisDayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetCache.onThisDayKind, provider: OnThisDayProvider()) { entry in
            OnThisDayView(entry: entry)
        }
        .configurationDisplayName("On this day")
        .description("What you saved on this day in past years.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct OnThisDayView: View {
    let entry: OnThisDayEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    private var perPage: Int {
        switch family {
        case .systemSmall: 1
        case .systemMedium: 3
        default: 4
        }
    }

    /// The saves this page shows: the arrow steps a page at a time and wraps round.
    private var shown: [WidgetSnapshot.Entry] {
        let all = entry.day?.entries ?? []
        guard all.count > perPage else { return all }
        let pages = Int((Double(all.count) / Double(perPage)).rounded(.up))
        let start = (entry.flips % pages) * perPage
        return Array(all[start..<min(all.count, start + perPage)])
    }

    private var canFlip: Bool { (entry.day?.entries.count ?? 0) > perPage }

    var body: some View {
        content
            .containerBackground(for: .widget) { WidgetStyle.background(scheme) }
    }

    @ViewBuilder private var content: some View {
        if entry.day == nil {
            WidgetNote(text: "Open Stello once to fill this in.").padding(14)
        } else if shown.isEmpty {
            WidgetNote(text: "Nothing saved around \(dayText) in past years.").padding(14)
        } else if family == .systemSmall, let only = shown.first {
            small(only)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                header
                if family == .systemLarge { large } else { medium }
            }
            .padding(14)
        }
    }

    // Small: one cover, edge to edge; tap opens it.
    private func small(_ e: WidgetSnapshot.Entry) -> some View {
        WidgetCover(thumb: e.thumb, title: e.title, radius: 0)
            .overlay(alignment: .bottomLeading) { GlassLabel(text: when(e)).padding(10) }
            .overlay(alignment: .topTrailing) { if canFlip { flipButton.padding(8) } }
            .widgetURL(WidgetCache.itemLink(e.slug))
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text(entry.day?.near == true ? "Around this day" : "On this day")
                .font(WidgetStyle.font(13))
                .foregroundStyle(WidgetStyle.secondary(scheme))
            Spacer(minLength: 4)
            if canFlip { flipButton }
        }
        .frame(height: 26)
    }

    // Medium: up to three covers side by side.
    private var medium: some View {
        HStack(spacing: 8) {
            ForEach(shown, id: \.slug) { e in tile(e) }
        }
    }

    // Large: a 2 × 2 of covers, each with its title under it.
    private var large: some View {
        let rows = stride(from: 0, to: shown.count, by: 2).map { Array(shown[$0..<min(shown.count, $0 + 2)]) }
        return VStack(spacing: 10) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 8) {
                    ForEach(rows[r], id: \.slug) { e in
                        VStack(alignment: .leading, spacing: 4) {
                            tile(e)
                            Text(e.title)
                                .font(WidgetStyle.font(12))
                                .foregroundStyle(WidgetStyle.text(scheme))
                                .lineLimit(1)
                        }
                    }
                    if rows[r].count == 1 { Color.clear.frame(maxWidth: .infinity) }
                }
            }
        }
    }

    private func tile(_ e: WidgetSnapshot.Entry) -> some View {
        Link(destination: WidgetCache.itemLink(e.slug)) {
            WidgetCover(thumb: e.thumb, title: e.title, radius: 10)
                .overlay(alignment: .bottomLeading) { GlassLabel(text: when(e), size: 10).padding(6) }
        }
    }

    private var flipButton: some View {
        Button(intent: NextOnThisDayIntent()) {
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(WidgetStyle.text(scheme))
                .frame(width: 26, height: 26)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Next")
    }

    private var dayText: String { entry.date.formatted(.dateTime.day().month(.abbreviated)) }

    /// "1 year ago", or the date itself for a save from a nearby day.
    private func when(_ e: WidgetSnapshot.Entry) -> String {
        if entry.day?.near == true { return e.addedAt.formatted(.dateTime.day().month(.abbreviated).year()) }
        let cal = Calendar.current
        let years = cal.component(.year, from: entry.date) - cal.component(.year, from: e.addedAt)
        return years == 1 ? "1 year ago" : "\(years) years ago"
    }
}
