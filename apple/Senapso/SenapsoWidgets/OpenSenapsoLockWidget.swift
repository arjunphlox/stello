import SwiftUI
import WidgetKit

#if os(iOS)
/// Lock Screen widget (iPhone, iPad): a tap opens Senapso where it was left.
struct OpenSenapsoLockWidget: Widget {
    static let kind = "com.arjunphlox.Senapso.OpenLock"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: OpenLockProvider()) { _ in
            OpenLockView()
        }
        .configurationDisplayName("Senapso")
        .description("Opens Senapso.")
        .supportedFamilies([.accessoryCircular, .accessoryInline])
    }
}

struct OpenLockEntry: TimelineEntry { let date: Date }

struct OpenLockProvider: TimelineProvider {
    func placeholder(in context: Context) -> OpenLockEntry { OpenLockEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (OpenLockEntry) -> Void) { completion(OpenLockEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<OpenLockEntry>) -> Void) {
        completion(Timeline(entries: [OpenLockEntry(date: .now)], policy: .never))
    }
}

/// No link: a widget tap opens the app as it was.
struct OpenLockView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryInline {
                Label("Senapso", systemImage: "square.grid.2x2")
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 20, weight: .medium))
                }
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .accessibilityLabel("Open Senapso")
    }
}
#endif
