import SwiftUI

/// The folders Stello shows, beside the account button in the bottom bar (Dec 1 2026:
/// it replaces the Calendar / Constellation switch). It names the folder, or how many
/// there are; a dot means one needs attention. Tap: the Folders list (add, replace,
/// remove), moved here from the account panel. Web twin: `#folders-btn` in app.js.
struct FolderButton: View {
    var compactPhone = false
    /// Narrow bars: the folder symbol only.
    var collapsed = false
    @Environment(\.appTheme) private var theme
    @State private var sources = FolderSources.shared
    @State private var open = false

    private var title: String {
        switch sources.folders.count {
        case 0: "Add folder"
        case 1: sources.folders[0].name
        default: "\(sources.folders.count) folders"
        }
    }

    private var needsAttention: Bool {
        sources.folders.contains { f in
            if case .unreachable? = sources.status[f.id] { return true }
            return sources.writeRefused.contains(f.id)
        }
    }

    var body: some View {
        let height = StelloLayout.controlBarHeight(compactPhone: compactPhone)
        let symbol = StelloLayout.controlBarSymbolSize(compactPhone: compactPhone)
        Button { open.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "folder")
                    .font(.system(size: symbol - 2, weight: .medium))
                if !collapsed {
                    Text(title)
                        .font(.karst(size: 14))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 180, alignment: .leading)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .foregroundStyle(theme.textPrimary)
            .padding(.horizontal, collapsed ? 0 : 14)
            .frame(minWidth: height, minHeight: height, maxHeight: height)
            .overlay(alignment: .topTrailing) {
                if needsAttention {
                    Circle().fill(Color.orange).frame(width: 7, height: 7).offset(x: collapsed ? -8 : -6, y: 7)
                }
            }
            .background(theme.surfaceRaised.opacity(StelloLayout.controlBarGlassFillOpacity), in: Capsule())
            .overlay(Capsule().stroke(open ? theme.accentColor : theme.border, lineWidth: 1))
            .glassEffect(.regular.interactive(), in: .capsule)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help("Folders")
        .accessibilityLabel("Folders: \(title)")
        .popover(isPresented: $open, arrowEdge: .top) {
            Form { FolderSourcesSection() }
                .formStyle(.grouped)
                .frame(minWidth: 340, idealWidth: 380, minHeight: 260, idealHeight: 420)
                .environment(\.appTheme, theme)
                .preferredColorScheme(theme.colorScheme)
                .presentationCompactAdaptation(.sheet)
        }
    }
}
