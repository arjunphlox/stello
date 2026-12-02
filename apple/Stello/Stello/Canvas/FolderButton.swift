import SwiftUI
import UniformTypeIdentifiers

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

/// Changes not saved to a folder file yet (plan step 2, Dec 2 2026: on Dec 1 the Mac
/// failed ~5,500 writes and said nothing). Shows in the bottom bar only while some are
/// owed; tap for the reason and one fix. Same size as the other bar pills. Web twin:
/// `#unsaved-btn` in app.js.
struct UnsavedPill: View {
    var compactPhone = false
    @Environment(\.appTheme) private var theme
    @State private var sources = FolderSources.shared
    @State private var open = false
    @State private var picking = false

    private var count: Int { sources.folders.isEmpty ? 0 : sources.unsavedCount }
    private var changes: String { count == 1 ? "1 change" : "\(count) changes" }

    private func unreachable(_ id: UUID) -> Bool {
        if case .unreachable? = sources.status[id] { return true }
        return false
    }

    /// The folder to pick again: one macOS refuses or Stello can't reach.
    private var blocked: FolderSources.Folder? {
        sources.folders.first { sources.writeRefused.contains($0.id) || unreachable($0.id) }
    }

    /// Where the changes should have gone: the blocked folder, else where new saves go.
    private var place: String {
        if blocked == nil, sources.folders.count > 1 { return "your folders" }
        guard let f = blocked ?? sources.folders.first(where: { $0.id == sources.savesFolderID }) else { return "your folder" }
        return f.displayPath.isEmpty ? f.name : f.displayPath
    }

    private var reason: String {
        if let f = blocked {
            return unreachable(f.id)
                ? "Stello can’t reach \(f.name). It may have moved. Pick the folder again and Stello saves them."
                : "\(f.name) doesn’t let Stello write to it right now. Pick the folder again to give Stello access, and Stello saves them."
        }
        return "\(sources.lastWriteError ?? "Saving to the folder failed.") Stello tries again every 20 seconds."
    }

    var body: some View {
        if count > 0 {
            let height = StelloLayout.controlBarHeight(compactPhone: compactPhone)
            let symbol = StelloLayout.controlBarSymbolSize(compactPhone: compactPhone)
            Button { open.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: symbol - 2, weight: .medium))
                        .foregroundStyle(Color.orange)
                    Text(compactPhone ? "\(count) not saved" : "\(changes) not saved")
                        .font(.karst(size: 14))
                        .lineLimit(1)
                        .fixedSize()
                }
                .foregroundStyle(theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(minHeight: height, maxHeight: height)
                .background(theme.surfaceRaised.opacity(StelloLayout.controlBarGlassFillOpacity), in: Capsule())
                .overlay(Capsule().stroke(open ? theme.accentColor : theme.border, lineWidth: 1))
                .glassEffect(.regular.interactive(), in: .capsule)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help("\(changes) not saved to \(place)")
            .accessibilityLabel("\(changes) not saved to \(place)")
            .popover(isPresented: $open, arrowEdge: .top) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(changes) not saved to \(place)")
                        .font(.karst(size: 15))
                        .foregroundStyle(theme.textPrimary)
                    Text(reason)
                        .font(.karst(.caption))
                        .foregroundStyle(theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(blocked == nil ? "Try again" : "Pick the folder again") {
                        if blocked == nil {
                            FolderWriteObserver.shared.poke()
                            open = false
                        } else {
                            open = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { picking = true }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.accentColor)
                }
                .padding(16)
                .frame(width: 320, alignment: .leading)
                .environment(\.appTheme, theme)
                .preferredColorScheme(theme.colorScheme)
                .presentationCompactAdaptation(.popover)
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
                guard case .success(let url) = result, let f = blocked else { return }
                _ = sources.replace(f.id, with: url)
                FolderWriteObserver.shared.poke()
            }
        }
    }
}
