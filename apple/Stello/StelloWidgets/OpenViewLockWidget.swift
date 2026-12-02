import AppIntents
import SwiftUI
import WidgetKit

#if os(iOS)
/// Lock Screen widget (iPhone, iPad): a tap opens Stello on a chosen view of the Canvas
/// (All, or a saved view), picked in Edit widget with the same list the Pictures widget uses.
struct LockViewIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Open a view"
    static let description = IntentDescription("Choose which view of the Canvas this widget opens.")

    @Parameter(title: "View")
    var view: ViewEntity?
}

struct OpenViewLockWidget: Widget {
    static let kind = "com.arjunphlox.Stello.OpenView"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: LockViewIntent.self, provider: OpenViewProvider()) { entry in
            OpenViewLockView(entry: entry)
        }
        .configurationDisplayName("Open a view")
        .description("Opens Stello on the view you choose.")
        .supportedFamilies([.accessoryCircular, .accessoryInline])
    }
}

struct OpenViewEntry: TimelineEntry {
    let date: Date
    let viewID: String
    let viewName: String
}

struct OpenViewProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> OpenViewEntry {
        OpenViewEntry(date: .now, viewID: WidgetCache.allViewID, viewName: "All")
    }

    func snapshot(for configuration: LockViewIntent, in context: Context) async -> OpenViewEntry {
        entry(configuration)
    }

    func timeline(for configuration: LockViewIntent, in context: Context) async -> Timeline<OpenViewEntry> {
        Timeline(entries: [entry(configuration)], policy: .never)
    }

    private func entry(_ configuration: LockViewIntent) -> OpenViewEntry {
        let v = configuration.view
        return OpenViewEntry(date: .now, viewID: v?.id ?? WidgetCache.allViewID, viewName: v?.name ?? "All")
    }
}

struct OpenViewLockView: View {
    let entry: OpenViewEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryInline {
                Label("Stello · \(entry.viewName)", systemImage: "square.grid.2x2")
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 20, weight: .medium))
                }
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(WidgetCache.viewLink(entry.viewID))
        .accessibilityLabel("Open \(entry.viewName) in Stello")
    }
}
#endif
