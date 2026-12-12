import ImageIO
import SwiftData
import SwiftUI

// Side by side (SaveFinders.swift).
// Web twin: app.js `Compare`.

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
                    .font(.karst(size: SenapsoLayout.pillFontSize))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                SenapsoGlassIconButton(systemName: "xmark", style: .controlBar,
                                      controlBarDiameter: SenapsoLayout.pillHeight,
                                      controlBarSymbolSize: SenapsoLayout.controlBarSymbolSize(compactPhone: phone),
                                      label: "Close", action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
            .frame(height: SenapsoLayout.pillHeight)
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
        .padding(SenapsoLayout.windowInset)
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

private extension String {
    var nilIfEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
