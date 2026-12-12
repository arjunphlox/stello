import SwiftUI
import SwiftData

/// Full-height right column panel — item detail OR a tool (filters / import / settings).
struct SidePanelView: View {
    let content: SidePanelContent
    let selectedItem: Item?
    let allItems: [Item]
    @Binding var selectedTagNames: Set<String>
    @Binding var needsReviewOnly: Bool
    var onClose: () -> Void
    var onSelectItem: ((Item) -> Void)? = nil

    @Environment(\.appTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.enrichmentCoordinator) private var enrichmentCoordinator

    var body: some View {
        Group {
            if content == .itemDetail {
                itemDetailPanel
            } else {
                toolPanel
            }
        }
        .background(content == .itemDetail ? Color.clear : theme.background)
        .clipShape(RoundedRectangle(cornerRadius: SenapsoLayout.panelCornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: SenapsoLayout.panelCornerRadius, style: .continuous)
                .stroke(theme.border, lineWidth: 1)
        }
    }

    // MARK: - Item detail (cover bleeds to top; floating glass close)

    private var itemDetailPanel: some View {
        ZStack(alignment: .topTrailing) {
            panelBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Legibility scrim behind the floating close control
            RadialGradient(
                colors: [.black.opacity(0.28), .clear],
                center: .topTrailing,
                startRadius: 0,
                endRadius: 72
            )
            .frame(width: 96, height: 96, alignment: .topTrailing)
            .allowsHitTesting(false)

            SenapsoGlassIconButton(
                systemName: "xmark",
                style: .circularGlass,
                label: "Close panel",
                action: onClose
            )
            .padding(.top, 12)
            .padding(.trailing, 12)
            .zIndex(1)
        }
    }

    // MARK: - Tool panels (header row + body)

    private var toolPanel: some View {
        VStack(spacing: 0) {
            panelHeader
            Divider().overlay(theme.border)
            panelBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var panelHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(headerTitle)
                .font(.karst(.headline))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(2)
            Spacer(minLength: 8)
            SenapsoGlassIconButton(
                systemName: "xmark",
                style: .circularGlass,
                label: "Close panel",
                action: onClose
            )
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(theme.backgroundSubtle)
    }

    private var headerTitle: String {
        switch content {
        case .itemDetail:
            let t = selectedItem?.title ?? ""
            return t.isEmpty ? "Untitled" : t
        case .filters:  return "Filters"
        case .import:   return "Add Item"
        case .settings: return "Settings"
        case .none:     return ""
        }
    }

    // MARK: - Body

    @ViewBuilder
    private var panelBody: some View {
        switch content {
        case .itemDetail:
            if let item = selectedItem {
                DetailView(item: item, embedsInPanel: true)
                    .environment(\.detailOpenItem, onSelectItem)
            } else {
                ContentUnavailableView("Select an item", systemImage: "photo.on.rectangle")
                    .foregroundStyle(theme.textSecondary)
            }
        case .filters:
            TagFilterContent(allItems: allItems, selectedTagNames: $selectedTagNames, needsReviewOnly: $needsReviewOnly)
        case .import:
            CaptureContent(onComplete: onClose)
        case .settings:
            SettingsPanelContent()
        case .none:
            EmptyView()
        }
    }
}

/// User Preferences body for the side panel — profile + theme + iCloud status + About.
struct SettingsPanelContent: View {
    var body: some View {
        SettingsScroll(bottom: 24)
    }
}

/// Settings in a popover or the side panel. On iPad and iPhone the Form scrolls by itself:
/// inside a ScrollView it has no height and draws nothing (blank Settings on iPad, Dec 5 2026).
struct SettingsScroll: View {
    let bottom: CGFloat

    var body: some View {
        #if os(macOS)
        ScrollView {
            UserPreferencesContent()
                .formStyle(.grouped)
                .padding(.bottom, bottom)
        }
        #else
        UserPreferencesContent()
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)   // the panel's own colour, as on the Mac
            .contentMargins(.bottom, bottom, for: .scrollContent)
        #endif
    }
}
