import AppIntents
import SwiftUI
import WidgetKit

/// Control Centre (and Lock Screen controls, Action button) on iPhone, iPad and Mac:
/// one tap saves what was copied. Nothing opens.
struct SaveCopiedControl: ControlWidget {
    static let kind = "com.arjunphlox.Stello.SaveCopied"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: SaveCopiedIntent()) {
                Label("Save copied", systemImage: "tray.and.arrow.down")
            }
        }
        .displayName("Save to Stello")
        .description("Saves the link, text or picture you copied.")
    }
}

#if os(iOS)
/// Lock Screen widget (iPhone, iPad): a tap opens Stello's add screen. Lock Screen
/// widgets can't take input, so the adding happens in the app.
struct AddToStelloLockWidget: Widget {
    static let kind = "com.arjunphlox.Stello.AddLock"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: AddLockProvider()) { _ in
            AddLockView()
        }
        .configurationDisplayName("Add to Stello")
        .description("Opens Stello's add screen.")
        .supportedFamilies([.accessoryCircular, .accessoryInline])
    }
}

struct AddLockEntry: TimelineEntry { let date: Date }

struct AddLockProvider: TimelineProvider {
    func placeholder(in context: Context) -> AddLockEntry { AddLockEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (AddLockEntry) -> Void) { completion(AddLockEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AddLockEntry>) -> Void) {
        completion(Timeline(entries: [AddLockEntry(date: .now)], policy: .never))
    }
}

struct AddLockView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryInline {
                Label("Add to Stello", systemImage: "plus")
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .medium))
                }
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(WidgetCache.captureLink)
        .accessibilityLabel("Add to Stello")
    }
}
#endif
