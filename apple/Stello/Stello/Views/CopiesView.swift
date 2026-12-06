import SwiftData
import SwiftUI

/// The tidy list of copies (Dec 6 2026): saves of the same picture, a group per picture,
/// with the better copy marked (the bigger picture, then the one with a link, then the one
/// with more notes and tags, then the older). Deleting a copy asks first, and its file
/// goes to the folder's .trash like any delete.
struct CopiesView: View {
    @Environment(\.appTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var lookAlikes = LookAlikes.shared
    @State private var groups: [[Item]]?
    @State private var asking: Item?
    var onOpen: (Item) -> Void = { _ in }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Copies")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                }
        }
        .task(id: lookAlikes.version) { await load() }
        .confirmationDialog(asking.map { "Delete “\(LookAlikeFilter.short($0.title))”?" } ?? "",
                            isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let item = asking { delete(item) }
                asking = nil
            }
            Button("Cancel", role: .cancel) { asking = nil }
        } message: {
            Text("Its file moves to the folder's Trash.")
        }
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 480)
        #endif
    }

    @ViewBuilder private var content: some View {
        if let groups {
            if groups.isEmpty {
                ContentUnavailableView("No copies", systemImage: "square.on.square",
                                       description: Text(lookAlikes.matrix?.count == 0
                                                         ? "Pictures are still being read. Copies show here once they are."
                                                         : "No two saves hold the same picture."))
            } else {
                List {
                    Section {
                        ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                            row(group)
                        }
                    } header: {
                        Text("\(groups.count) pictures saved more than once. The better copy is marked.")
                            .textCase(nil)
                    }
                }
            }
        } else {
            ProgressView("Reading pictures…").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func row(_ group: [Item]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(group.enumerated()), id: \.element.id) { index, item in
                    copy(item, better: index == 0)
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func copy(_ item: Item, better: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { onOpen(item); dismiss() } label: {
                LookThumb(item: item, pixels: 360)
                    .frame(width: 140, height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Open")
            Text(item.title.isEmpty ? "Untitled" : item.title)
                .font(.karst(.footnote, weight: .medium))
                .lineLimit(2)
                .frame(width: 140, alignment: .leading)
            Text(detail(item))
                .font(.karst(.caption))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
                .frame(width: 140, alignment: .leading)
            if better {
                Text("Better copy")
                    .font(.karst(.caption, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
            } else {
                Button("Delete…", role: .destructive) { asking = item }
                    .buttonStyle(.borderless)
                    .font(.karst(.caption))
            }
        }
    }

    private func detail(_ item: Item) -> String {
        var parts: [String] = []
        if let img = item.coverImage, let w = img.width, let h = img.height { parts.append("\(w)×\(h)") }
        parts.append(item.domain?.isEmpty == false ? item.domain! : "No link")
        return parts.joined(separator: " · ")
    }

    private func load() async {
        await lookAlikes.prepare(context.container)
        let ids = lookAlikes.allCopies()
        let all = Set(ids.flatMap { $0 })
        let descriptor = FetchDescriptor<Item>(predicate: #Predicate<Item> { all.contains($0.id) })
        let byID = Dictionary(((try? context.fetch(descriptor)) ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        groups = ids.compactMap { g in
            let items = g.compactMap { byID[$0] }.sorted(by: Self.better)
            return items.count > 1 ? items : nil
        }
        .sorted { ($0.first?.addedAt ?? .distantPast) > ($1.first?.addedAt ?? .distantPast) }
    }

    private func delete(_ item: Item) {
        _ = BulkActions.delete([item], context: context)
        groups = groups?.compactMap { g in
            let left = g.filter { $0.id != item.id }
            return left.count > 1 ? left : nil
        }
    }

    /// True when `a` is the better copy to keep.
    static func better(_ a: Item, _ b: Item) -> Bool {
        let pa = pixels(a), pb = pixels(b)
        if pa != pb { return pa > pb }
        let la = !(a.sourceURL ?? "").isEmpty, lb = !(b.sourceURL ?? "").isEmpty
        if la != lb { return la }
        let da = detailCount(a), db = detailCount(b)
        if da != db { return da > db }
        return a.addedAt < b.addedAt
    }

    private static func pixels(_ item: Item) -> Int {
        guard let img = item.coverImage, let w = img.width, let h = img.height else { return 0 }
        return w * h
    }

    private static func detailCount(_ item: Item) -> Int {
        item.tags.count + (item.snippets?.count ?? 0) + ((item.bodyMarkdown ?? "").isEmpty ? 0 : 3)
    }
}
