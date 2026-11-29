import SwiftUI

/// Bottom control row — account, view switch, search, Filter, Add (web order, PR #99) — floats over the grid.
struct GridBottomControlBar: View {
    @Binding var searchText: String
    var hasActiveFilters: Bool = false
    var isFilterPanelOpen: Bool = false
    var isImportPanelOpen: Bool = false
    var isSettingsPanelOpen: Bool = false
    var forceFilterHover: Bool = false
    /// iPhone compact — 44pt controls.
    var compactPhone: Bool = false
    let onAdd: () -> Void
    let onFilter: () -> Void
    let onSettings: () -> Void

    @Environment(UserProfileStore.self) private var profile

    private var buttonSize: CGFloat {
        StelloLayout.controlBarButtonDiameter(compactPhone: compactPhone)
    }

    private var symbolSize: CGFloat {
        StelloLayout.controlBarSymbolSize(compactPhone: compactPhone)
    }

    var body: some View {
        // Narrow grid column (Split, small windows): the view switch folds into one
        // button so the search field keeps room for its prompt.
        ViewThatFits(in: .horizontal) {
            row(collapsedSwitch: false)
            row(collapsedSwitch: true)
        }
        .frame(maxWidth: .infinity)
    }

    private func row(collapsedSwitch: Bool) -> some View {
        HStack(spacing: StelloLayout.controlBarSpacing) {
            StelloGlassIconButton(
                systemName: "person.crop.circle.fill",
                style: .controlBarAvatar,
                isActive: isSettingsPanelOpen,
                avatarImage: profile.avatarImage(),
                controlBarDiameter: buttonSize,
                controlBarSymbolSize: symbolSize,
                label: "Settings",
                action: onSettings
            )
            .id(profile.avatarRevision)
            CanvasModeSwitch(compactPhone: compactPhone, collapsed: collapsedSwitch)
            FloatingSearchField(text: $searchText, compactPhone: compactPhone)
            StelloGlassIconButton(
                systemName: "line.3.horizontal.decrease",
                style: .controlBar,
                isActive: isFilterPanelOpen || hasActiveFilters,
                forceHover: forceFilterHover,
                controlBarDiameter: buttonSize,
                controlBarSymbolSize: symbolSize,
                label: "Filters",
                action: onFilter
            )
            StelloGlassIconButton(
                systemName: "plus",
                style: .controlBar,
                isActive: isImportPanelOpen,
                controlBarDiameter: buttonSize,
                controlBarSymbolSize: symbolSize,
                label: "Add",
                action: onAdd
            )
        }
    }
}

/// Capsule Liquid Glass search field — shares material with the bottom control bar buttons.
struct FloatingSearchField: View {
    @Binding var text: String
    var compactPhone: Bool = false

    @Environment(\.appTheme) private var theme

    private var barHeight: CGFloat {
        StelloLayout.controlBarHeight(compactPhone: compactPhone)
    }

    private var symbolSize: CGFloat {
        StelloLayout.controlBarSymbolSize(compactPhone: compactPhone)
    }

    var body: some View {
        ZStack {
            Capsule()
                .fill(theme.surfaceRaised.opacity(StelloLayout.controlBarGlassFillOpacity))
            Capsule()
                .stroke(theme.border, lineWidth: 1)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: symbolSize, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                TextField(
                    "",
                    text: $text,
                    prompt: Text("Search").foregroundStyle(theme.textSecondary)
                )
                .textFieldStyle(.plain)
                .foregroundStyle(theme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, compactPhone ? 18 : 16)
        }
        .frame(height: barHeight)
        // Room for the prompt; ViewThatFits in the bar folds the view switch first.
        .frame(minWidth: 120, maxWidth: .infinity)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

/// Legacy alias — use `GridBottomControlBar` for the full row.
struct FloatingSearchBar: View {
    @Binding var text: String

    var body: some View {
        FloatingSearchField(text: $text)
    }
}

/// The calendar's full view (web `#tg-acts`): the search bar's place holds what you can do
/// with the open save. Separate glass pills on Mac and iPad; one shared container on
/// iPhone, like Photos.
struct TimeGridActionBar: View {
    let item: Item
    var compactPhone: Bool = false
    var isSettingsPanelOpen: Bool = false
    var isImportPanelOpen: Bool = false
    var detailsOpen: Bool = false
    let onDetails: () -> Void
    let onAdd: () -> Void
    let onSettings: () -> Void

    @Environment(UserProfileStore.self) private var profile
    @Environment(\.appTheme) private var theme
    @Environment(\.openURL) private var openURL
    @State private var canvasVersion = 0

    private var height: CGFloat { StelloLayout.controlBarHeight(compactPhone: compactPhone) }
    private var buttonSize: CGFloat { StelloLayout.controlBarButtonDiameter(compactPhone: compactPhone) }
    private var symbolSize: CGFloat { StelloLayout.controlBarSymbolSize(compactPhone: compactPhone) }
    private var url: URL? { item.sourceURL.flatMap { URL(string: $0) } }
    private var onCanvas: Bool {
        let _ = canvasVersion
        return CanvasStore.shared.doc.contains(item.slug)
    }

    var body: some View {
        HStack(spacing: StelloLayout.controlBarSpacing) {
            StelloGlassIconButton(
                systemName: "person.crop.circle.fill", style: .controlBarAvatar, isActive: isSettingsPanelOpen,
                avatarImage: profile.avatarImage(), controlBarDiameter: buttonSize, controlBarSymbolSize: symbolSize,
                label: "Settings", action: onSettings)
            .id(profile.avatarRevision)
            Spacer(minLength: 0)
            actions
            Spacer(minLength: 0)
            StelloGlassIconButton(
                systemName: "plus", style: .controlBar, isActive: isImportPanelOpen,
                controlBarDiameter: buttonSize, controlBarSymbolSize: symbolSize, label: "Add", action: onAdd)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var actions: some View {
        if compactPhone {
            HStack(spacing: 0) { buttons(labels: false) }
                .padding(.horizontal, 4)
                .frame(height: height)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(theme.surfaceRaised.opacity(StelloLayout.controlBarGlassFillOpacity)))
                .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                .glassEffect(.regular.interactive(), in: .capsule)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { buttons(labels: true) }
                HStack(spacing: 8) { buttons(labels: false) }
            }
        }
    }

    @ViewBuilder private func buttons(labels: Bool) -> some View {
        if let url {
            pill("arrow.up.right.square", "Open link", labels: labels) { openURL(url) }
        }
        pill("info.circle", "Details", labels: labels, on: detailsOpen, action: onDetails)
        pill("point.3.connected.trianglepath.dotted", onCanvas ? "On canvas" : "Add to canvas", labels: labels, on: onCanvas) {
            if !onCanvas { _ = BulkActions.addToCanvas([item]); canvasVersion &+= 1 }
        }
        if let url {
            ShareLink(item: url) { pillLabel("square.and.arrow.up", "Share", labels: labels, on: false) }
                .buttonStyle(.plain)
        }
        Menu {
            if let url {
                Button("Copy link") { Self.copy(url.absoluteString) }
            }
            Button("Copy title") { Self.copy(item.title) }
        } label: {
            pillLabel("ellipsis", "More", labels: false, on: false)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func pill(_ icon: String, _ text: String, labels: Bool, on: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { pillLabel(icon, text, labels: labels, on: on) }
            .buttonStyle(.plain)
            .help(text)
            .accessibilityLabel(text)
    }

    @ViewBuilder private func pillLabel(_ icon: String, _ text: String, labels: Bool, on: Bool) -> some View {
        let content = HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 15, weight: .medium))
            if labels { Text(text).font(.karst(size: 14)).lineLimit(1) }
        }
        .foregroundStyle(on ? theme.accentContrast : theme.textPrimary)
        .padding(.horizontal, labels ? 16 : (compactPhone ? 12 : 0))
        .frame(minWidth: labels ? nil : (compactPhone ? 44 : height), minHeight: compactPhone ? height - 8 : height)
        .contentShape(Capsule())
        if compactPhone {
            content.background(Capsule().fill(on ? theme.accentColor : .clear)).frame(maxWidth: .infinity)
        } else {
            content
                .background(Capsule().fill(on ? theme.accentColor : theme.surfaceRaised.opacity(StelloLayout.controlBarGlassFillOpacity)))
                .overlay(Capsule().stroke(on ? .clear : theme.border, lineWidth: 1))
                .glassEffect(.regular.interactive(), in: .capsule)
        }
    }

    private static func copy(_ s: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
        #else
        UIPasteboard.general.string = s
        #endif
    }
}
