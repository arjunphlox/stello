import ImageIO
import SwiftData
import SwiftUI

// Side by side and the Cover's "New in your folders" strip (SaveFinders.swift).
// Web twins: app.js `Compare`, timegrid.js `#tg-news`.

// MARK: - Side by side

/// 2 to 4 saves at one height, each as tall as fits so every picture shows whole, with
/// its size, colours and source under it. A tap on a picture opens that save. Opened
/// from the selection's menu (BulkMenuItems).
struct CompareView: View {
    let items: [Item]
    var onClose: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var images: [UUID: CGImage] = [:]
    @State private var pixels: [UUID: (Int, Int)] = [:]
    @FocusState private var focused: Bool

    private var phone: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Side by side")
                    .font(.karst(size: StelloLayout.pillFontSize))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                StelloGlassIconButton(systemName: "xmark", style: .controlBar,
                                      controlBarDiameter: StelloLayout.pillHeight,
                                      controlBarSymbolSize: StelloLayout.controlBarSymbolSize(compactPhone: phone),
                                      label: "Close", action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
            .frame(height: StelloLayout.pillHeight)
            GeometryReader { geo in
                let gap: CGFloat = 12
                let caption: CGFloat = 90
                let aspects = items.map(aspect)
                let byWidth = (geo.size.width - gap * CGFloat(items.count - 1)) / max(0.1, aspects.reduce(0) { $0 + min($1, 2) })
                let h = max(120, phone ? geo.size.height * 0.62 : min(geo.size.height - caption, byWidth))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: gap) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { k, item in
                            column(item, height: h, aspect: aspects[k])
                        }
                    }
                    .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                }
            }
        }
        .padding(StelloLayout.windowInset)
        .background(theme.background.opacity(0.96).ignoresSafeArea())
        .background(.ultraThinMaterial)
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onKeyPress(.escape) { onClose(); return .handled }
        .task { await loadAll() }
        .accessibilityAddTraits(.isModal)
    }

    private func aspect(_ item: Item) -> CGFloat {
        if let p = pixels[item.id], p.1 > 0 { return CGFloat(p.0) / CGFloat(p.1) }
        if let c = item.coverImage, let w = c.width, let h = c.height, w > 0, h > 0 { return CGFloat(w) / CGFloat(h) }
        let a = item.renderedCoverAspect
        return a > 0 ? CGFloat(a) : 0.8
    }

    private func column(_ item: Item, height h: CGFloat, aspect a: CGFloat) -> some View {
        let w = h * min(a, 2)
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                onClose()
                WidgetLinks.shared.openSlug = item.slug   // the calendar opens it in the detail view
            } label: {
                ZStack {
                    theme.surfaceRaised
                    if let img = images[item.id] {
                        Image(decorative: img, scale: 1).resizable().aspectRatio(contentMode: .fit)
                    }
                }
                .frame(width: w, height: h)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(item.title)")
            Text(item.title.isEmpty ? item.displayLink : item.title)
                .font(.karst(.callout))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            if let p = pixels[item.id] ?? item.coverImage.flatMap({ c in c.width.flatMap { w in c.height.map { (w, $0) } } }) {
                Text("\(p.0) × \(p.1) px")
                    .font(.karst(.footnote))
                    .foregroundStyle(theme.textSecondary)
            }
            let palette = item.palette.compactMap(ColourMatch.normalized)
            if !palette.isEmpty {
                HStack(spacing: 4) {
                    ForEach(palette, id: \.self) { hex in
                        Circle().fill(Color(hex: hex)).overlay(Circle().stroke(theme.border, lineWidth: 1))
                            .frame(width: 14, height: 14)
                    }
                }
                .accessibilityHidden(true)
            }
            if let source = item.domain?.nilIfEmpty ?? item.sourceURL?.nilIfEmpty {
                if let url = item.sourceURL.flatMap(URL.init(string:)) {
                    Link(source, destination: url)
                        .font(.karst(.footnote))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                } else {
                    Text(source).font(.karst(.footnote)).foregroundStyle(theme.textSecondary).lineLimit(1)
                }
            }
        }
        .frame(width: w, alignment: .leading)
    }

    private func loadAll() async {
        for item in items {
            let key = "compare-\(item.id.uuidString)"
            if let data = item.coverImage?.data, !data.isEmpty {
                if let p = CoverImageCache.pixelSize(of: data) { pixels[item.id] = (p.width, p.height) }
                images[item.id] = await CoverImageCache.decode(data, key: key, maxPixels: 1600)
            } else if let url = FolderCovers.shared.url(for: item.id) {
                if let p = Self.filePixels(url) { pixels[item.id] = p }
                images[item.id] = await CoverImageCache.decodeFile(url, key: key, maxPixels: 1600, cover: nil)
            }
        }
    }

    /// A picture file's size, read from its header only.
    nonisolated private static func filePixels(_ url: URL) -> (Int, Int)? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }
}

// MARK: - New in your folders

/// The Cover's strip of what arrived or changed in the folders since the last look
/// (FolderNews): up to 8 pictures (a tap opens the save), See all (filters the calendar to
/// them), and a cross that marks them seen.
struct FolderNewsStrip: View {
    var compactPhone: Bool
    var onSeeAll: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.modelContext) private var context
    @State private var news = FolderNews.shared
    @State private var shown: [Item] = []

    private var unseen: [(id: UUID, entry: FolderNews.Entry)] { news.unseen }

    var body: some View {
        let list = unseen
        let key = list.map { $0.id.uuidString }.joined()
        ZStack {
            // Reads the pictures' saves whenever the news changes (also while nothing shows).
            Color.clear.frame(width: 1, height: 1)
                .task(id: key) {
                    let ids = list.prefix(8).map { $0.id }
                    guard !ids.isEmpty else { shown = []; return }
                    let found = (try? context.fetch(FetchDescriptor<Item>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
                    let order = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
                    shown = found.sorted { (order[$0.id] ?? 0) < (order[$1.id] ?? 0) }
                }
            if !list.isEmpty && !shown.isEmpty {
                HStack(spacing: 8) {
                    let changed = list.filter { $0.entry.how == .changed }.count
                    let line = changed == list.count ? "\(list.count) changed"
                        : changed > 0 ? "\(list.count - changed) new, \(changed) changed" : "\(list.count) new"
                    HStack(spacing: 6) {
                        Text("New in your folders").foregroundStyle(theme.textPrimary)
                        if !compactPhone { Text(line).foregroundStyle(theme.textSecondary) }
                    }
                    .font(.karst(size: StelloLayout.pillFontSize))
                    .lineLimit(1)
                    .fixedSize()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(shown) { item in
                                Button { WidgetLinks.shared.openSlug = item.slug } label: {
                                    NewsThumb(item: item)
                                        .frame(width: StelloLayout.pillHeight, height: StelloLayout.pillHeight)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .help(item.title)
                                .accessibilityLabel("Open \(item.title)")
                            }
                        }
                    }
                    Button("See all") { onSeeAll() }
                        .buttonStyle(.plain)
                        .font(.karst(size: StelloLayout.pillFontSize))
                        .foregroundStyle(theme.textPrimary)
                        .padding(.horizontal, StelloLayout.pillPadding)
                        .frame(height: StelloLayout.pillHeight)
                        .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                        .contentShape(Capsule())
                    Button { news.markSeen() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: StelloLayout.pillHeight, height: StelloLayout.pillHeight)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Mark as seen")
                    .accessibilityLabel("Mark as seen")
                }
                .padding(.leading, compactPhone ? 12 : 16)
                .padding(.trailing, 6)
                .frame(height: StelloLayout.pillHeight + 16)
                .background(Capsule().fill(theme.surfaceRaised.opacity(StelloLayout.controlBarGlassFillOpacity)))
                .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                .glassEffect(.regular, in: .capsule)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("New in your folders")
            }
        }
    }
}

/// A small square picture of a save for the news strip.
private struct NewsThumb: View {
    let item: Item
    @Environment(\.appTheme) private var theme
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            theme.surfaceRaised
            if let image { Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill) }
        }
        .task(id: item.id) {
            let key = "news-\(item.id.uuidString)"
            if let data = item.coverImage?.data, !data.isEmpty {
                image = await CoverImageCache.decode(data, key: key, maxPixels: 160)
            } else if let url = FolderCovers.shared.url(for: item.id) {
                image = await CoverImageCache.decodeFile(url, key: key, maxPixels: 160, cover: nil)
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
