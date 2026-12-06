import SwiftData
import SwiftUI

/// The details panel's "Looks like" card (Dec 6 2026): this save's copies first, then its
/// closest look-alikes, as small pictures; a tap opens one, "Show all" puts them in the
/// grid (`LookAlikeFilter`). Shown only once the save has a fingerprint, and the
/// fingerprints are read only when a panel with this card opens.
struct LookAlikeCard: View {
    let item: Item

    @Environment(\.appTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(\.detailOpenItem) private var openItem
    @State private var lookAlikes = LookAlikes.shared
    @State private var shown: [Shown] = []
    @State private var copyCount = 0
    /// The better copy of this save's picture (maybe this save itself); nil with no copies.
    @State private var betterID: UUID?
    @State private var asking = false

    static let limit = 8

    struct Shown: Identifiable {
        let item: Item
        let isCopy: Bool
        var id: UUID { item.id }
    }

    var body: some View {
        VStack(spacing: 0) {
            if !shown.isEmpty {
                SubCard(title: copyCount > 0 ? "Copies and look-alikes" : "Looks like") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(shown) { s in
                                Button { openItem?(s.item) } label: { thumb(s) }
                                    .buttonStyle(.plain)
                                    .help(s.isCopy ? "Copy: \(s.item.title)" : s.item.title)
                                    .accessibilityLabel(s.isCopy ? "Copy: \(s.item.title)" : s.item.title)
                            }
                        }
                    }
                    if let betterID {
                        // Which copy to keep, said where the copies are (no separate list).
                        VStack(alignment: .leading, spacing: 4) {
                            Text(betterID == item.id ? "This is the better copy." : "A better copy is saved.")
                                .font(.karst(.subheadline))
                                .foregroundStyle(theme.textSecondary)
                            if betterID != item.id {
                                Button("Delete this copy…") { asking = true }
                                    .buttonStyle(.plain)
                                    .font(.karst(.subheadline, weight: .medium))
                                    .foregroundStyle(.red)
                            }
                        }
                    }
                    Button("Show all in the grid") { LookAlikeFilter.shared.show(item) }
                        .buttonStyle(.plain)
                        .font(.karst(.subheadline, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                }
            }
        }
        .confirmationDialog("Delete “\(LookAlikeFilter.short(item.title))”?", isPresented: $asking, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { _ = BulkActions.delete([item], context: context) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its file moves to the folder's Trash.")
        }
        .task(id: TaskKey(id: item.id, version: lookAlikes.version, hasPrint: item.lookPrint != nil)) { await load() }
    }

    private struct TaskKey: Equatable { let id: UUID; let version: Int; let hasPrint: Bool }

    private func thumb(_ s: Shown) -> some View {
        LookThumb(item: s.item)
            .frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                if s.isCopy {
                    Text(s.id == betterID ? "Better" : "Copy")
                        .font(.karst(.caption2, weight: .semibold))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.thinMaterial, in: Capsule())
                        .padding(4)
                }
            }
    }

    private func load() async {
        guard item.lookPrint != nil else { shown = []; return }
        await lookAlikes.prepare(context.container)
        let copies = lookAlikes.copies(of: item.id)
        let alike = lookAlikes.similar(to: item.id, limit: Self.limit + copies.count).map(\.id).filter { !copies.contains($0) }
        let ids = Array((copies + alike).prefix(Self.limit))
        let found = fetch(ids)
        copyCount = copies.count
        let group = [item] + copies.compactMap { found[$0] }
        betterID = copies.isEmpty ? nil : group.reduce(item) { LookAlikeFilter.better($1, $0) ? $1 : $0 }.id
        shown = ids.compactMap { id in found[id].map { Shown(item: $0, isCopy: copies.contains(id)) } }
    }

    private func fetch(_ ids: [UUID]) -> [UUID: Item] {
        guard !ids.isEmpty else { return [:] }
        let descriptor = FetchDescriptor<Item>(predicate: #Predicate<Item> { ids.contains($0.id) })
        return Dictionary(((try? context.fetch(descriptor)) ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }
}

/// A small square picture of a save's cover, from the library's bytes or the folder's file.
struct LookThumb: View {
    let item: Item
    var pixels = 200

    @Environment(\.appTheme) private var theme
    @State private var decodedKey: String?

    private var cover: ItemImage? { item.coverImage }
    private var bytes: Int { cover?.renderableByteCount ?? 0 }
    private var file: URL? { bytes == 0 ? FolderCovers.shared.url(for: item.id) : nil }
    private var base: String { file != nil ? FolderCovers.key(item.id) : "\(item.id.uuidString)-\(bytes)" }
    private var key: String { "\(base)-look\(pixels)" }

    var body: some View {
        let _ = decodedKey
        ZStack {
            theme.surfaceRaised
            if let bitmap = CoverImageCache.decodedImage(forKey: key) ?? CoverImageCache.anyDecodedImage(forCover: base) {
                Image(decorative: bitmap, scale: 1).resizable().aspectRatio(contentMode: .fill)
            }
        }
        .task(id: key) {
            if CoverImageCache.reusable(key: key, maxPixels: pixels, cover: base) != nil { decodedKey = key; return }
            if let file {
                if await CoverImageCache.decodeFile(file, key: key, maxPixels: pixels, cover: base) != nil { decodedKey = key }
            } else if let data = cover?.data, await CoverImageCache.decode(data, key: key, maxPixels: pixels, cover: base) != nil {
                decodedKey = key
            }
        }
    }
}
