import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Picking the canvas (Edit widget)

struct CanvasEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Canvas"
    static let defaultQuery = CanvasQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct CanvasQuery: EntityQuery {
    private func all() -> [CanvasEntity] {
        (WidgetCache.read()?.canvases ?? []).map { CanvasEntity(id: $0.id, name: $0.name) }
    }

    func entities(for identifiers: [String]) async throws -> [CanvasEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [CanvasEntity] { all() }

    /// No pick yet: the canvas open in Stello.
    func defaultResult() async -> CanvasEntity? { all().first }
}

struct PinCanvasIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Pinned canvas"
    static let description = IntentDescription("Choose the canvas this widget shows.")

    @Parameter(title: "Canvas")
    var canvas: CanvasEntity?
}

// MARK: - Timeline

struct PinnedCanvasEntry: TimelineEntry {
    let date: Date
    let canvas: WidgetSnapshot.Canvas?
    /// No canvas kept on this device yet.
    let none: Bool
}

struct PinnedCanvasProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PinnedCanvasEntry {
        PinnedCanvasEntry(date: .now, canvas: nil, none: false)
    }

    func snapshot(for configuration: PinCanvasIntent, in context: Context) async -> PinnedCanvasEntry {
        entry(configuration)
    }

    func timeline(for configuration: PinCanvasIntent, in context: Context) async -> Timeline<PinnedCanvasEntry> {
        // The app reloads this when the canvas changes, so no schedule of its own.
        Timeline(entries: [entry(configuration)], policy: .never)
    }

    private func entry(_ configuration: PinCanvasIntent) -> PinnedCanvasEntry {
        let list = WidgetCache.read()?.canvases ?? []
        let pick = configuration.canvas.flatMap { c in list.first { $0.id == c.id } } ?? list.first
        return PinnedCanvasEntry(date: .now, canvas: pick, none: list.isEmpty)
    }
}

// MARK: - Widget

struct PinnedCanvasWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetCache.canvasKind, intent: PinCanvasIntent.self,
                               provider: PinnedCanvasProvider()) { entry in
            PinnedCanvasView(entry: entry)
        }
        .configurationDisplayName("Pinned canvas")
        .description("A canvas you're working on, at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}

struct PinnedCanvasView: View {
    let entry: PinnedCanvasEntry
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .containerBackground(for: .widget) { WidgetStyle.background(scheme) }
            .widgetURL(entry.canvas.map { WidgetCache.canvasLink($0.id) })
    }

    @ViewBuilder private var content: some View {
        if let canvas = entry.canvas {
            ZStack(alignment: .bottomLeading) {
                if canvas.cards.isEmpty {
                    WidgetNote(text: "Drag saves onto this canvas in Stello.")
                        .padding(EdgeInsets(top: 14, leading: 14, bottom: 46, trailing: 14))
                } else {
                    map(canvas)
                }
                GlassLabel(text: label(canvas), size: family == .systemSmall ? 10 : 11)
                    .padding(10)
            }
        } else {
            WidgetNote(text: entry.none ? "Open a canvas in Stello once to pin it here." : "")
                .padding(14)
        }
    }

    /// The cards where they sit on the canvas, scaled to fit the widget.
    private func map(_ canvas: WidgetSnapshot.Canvas) -> some View {
        GeometryReader { geo in
            let minX = canvas.cards.map(\.x).min() ?? 0
            let minY = canvas.cards.map(\.y).min() ?? 0
            let maxX = canvas.cards.map { $0.x + $0.w }.max() ?? 1
            let maxY = canvas.cards.map { $0.y + $0.h }.max() ?? 1
            let pad: CGFloat = 12
            let box = CGSize(width: max(1, geo.size.width - 2 * pad), height: max(1, geo.size.height - 2 * pad - 30))
            let k = min(box.width / max(1, maxX - minX), box.height / max(1, maxY - minY), 0.6)
            let offX = pad + (box.width - (maxX - minX) * k) / 2
            let offY = pad + (box.height - (maxY - minY) * k) / 2
            ZStack(alignment: .topLeading) {
                ForEach(canvas.cards, id: \.slug) { card in
                    WidgetCover(thumb: card.thumb, title: k * card.w >= 70 ? card.title : "", radius: max(3, 10 * k))
                        .frame(width: card.w * k, height: card.h * k)
                        .offset(x: offX + (card.x - minX) * k, y: offY + (card.y - minY) * k)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }

    private func label(_ canvas: WidgetSnapshot.Canvas) -> String {
        guard family != .systemSmall, canvas.total > 0 else { return canvas.name }
        return "\(canvas.name) · \(canvas.total) \(canvas.total == 1 ? "save" : "saves")"
    }
}
