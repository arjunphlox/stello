import SwiftUI
import SwiftData
import Combine
import ImageIO
#if os(macOS)
import AppKit
#endif


/// World point `p` shows at screen `p * k + (x, y)` (the canvas's convention).
struct TimeGridCamera: Equatable {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var k: CGFloat = 1

    func toScreen(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * k + x, y: p.y * k + y) }
    func toScreen(_ r: CGRect) -> CGRect { CGRect(x: r.minX * k + x, y: r.minY * k + y, width: r.width * k, height: r.height * k) }
    func toWorld(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - x) / k, y: (p.y - y) / k) }
    func toWorld(_ r: CGRect) -> CGRect { CGRect(x: (r.minX - x) / k, y: (r.minY - y) / k, width: r.width / k, height: r.height / k) }
    func centre(_ size: CGSize) -> CGPoint { toWorld(CGPoint(x: size.width / 2, y: size.height / 2)) }

    mutating func zoom(to nk: CGFloat, anchor: CGPoint) {
        let w = toWorld(anchor)
        k = nk
        x = anchor.x - w.x * nk
        y = anchor.y - w.y * nk
    }

    static func centred(on p: CGPoint, k: CGFloat, size: CGSize) -> TimeGridCamera {
        TimeGridCamera(x: size.width / 2 - p.x * k, y: size.height / 2 - p.y * k, k: k)
    }
}

/// A fly-to or a momentum glide, worked out from the clock so every layer (cards,
/// brackets, frame) moves together inside one `TimelineView`.
struct TimeGridMotion {
    enum Kind {
        case fly(from: TimeGridCamera, to: TimeGridCamera)
        case glide(from: TimeGridCamera, velocity: CGVector)
    }
    static let friction: Double = 4.2
    let id = UUID()
    let kind: Kind
    let start: Date
    let duration: Double
}

struct TimeGridView: View {
    let items: [Item]
    /// Slugs that pass search + filters; nil = everything.
    let matches: Set<String>?
    let libraryCount: Int
    /// Window safe area at the top (iPhone status bar).
    var topInset: CGFloat = 0
    /// Width of the window buttons that sit on the frame line, top left (0 = none).
    var windowButtons: CGFloat = 0
    /// The old grid's column count at this window width: the cards' title and
    /// pill sizes follow it, so they match the grid card exactly.
    var gridColumns: Int = 6
    /// Room the bottom bar takes.
    var bottomReserve: CGFloat = 64
    /// Details for a save (the side panel on Mac/iPad, the detail screen on iPhone).
    var onOpen: (Item) -> Void
    /// The full view opened (a save) or closed (nil): the bottom bar swaps search for its actions.
    var onFullView: (Item?) -> Void = { _ in }
    /// Set by the bottom bar's buttons: step to an older (-1) or newer (+1) save, or 0 to go back.
    var fullStep: TimeGridStep? = nil
    /// The save the details panel shows, if it's open: it follows the full view's steps.
    var detailsSlug: String? = nil

    static let col = TimeGridLayout.column
    static let inset: CGFloat = 16
    static let radius: CGFloat = 14
    /// Mac: the frame sits 24 in on the sides, the top and above the bar (top line through the window buttons'
    /// centre, where macOS puts them in a short title bar) with a 12 smooth corner,
    /// and its top-left corner opens around the buttons and the pill. Elsewhere the
    /// prototype's 16 / 14 with the corner drawn.
    #if os(macOS)
    private let inset = StelloLayout.calendarFrameInset
    private let frameTop = StelloLayout.calendarFrameTop
    private let radius = StelloLayout.calendarFrameRadius
    private var openCorner: Bool { windowButtons > 0 }
    #else
    private let inset = Self.inset
    private let frameTop = Self.inset
    private let radius = Self.radius
    private let openCorner = false
    #endif
    /// A column narrower than this on screen: paint small pictures instead of cards.
    static let paintColumn: CGFloat = 36
    /// More cards than this in view: paint.
    static let cardCap = 160
    static let taglines = ["Explore", "Stellate", "Connect the dots", "Think in constellations",
                           "See the pattern, not the pile", "Collect to connect", "Saved, not forgotten"]

    @Environment(\.appTheme) private var theme
    @Environment(\.modelContext) private var context
    @Environment(LibraryWindow.self) private var libraryWindow: LibraryWindow?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    @State private var year = TimeGridDates.homeWeek().year
    @State private var layout = TimeGridLayout()
    @State private var layoutKey = ""
    @State private var layoutSize: CGSize = .zero
    @State private var colors: [Int: Color] = [:]
    /// `items[i].id`, read once per layout: SwiftData getters are too slow to call per frame.
    @State private var ids: [UUID] = []
    @State private var cam = TimeGridCamera()
    @State private var motion: TimeGridMotion?
    @State private var filled = true
    @State private var placed = false
    @State private var size: CGSize = .zero
    @State private var panStart: TimeGridCamera?
    @State private var pinchStart: TimeGridCamera?
    @State private var live = false
    @State private var liveToken = 0
    @State private var settleToken = 0
    @State private var labelMain = ""
    @State private var labelWeek = ""
    @State private var lastLabelAt = Date.distantPast
    @State private var pillWidth: CGFloat = 120
    /// `-screenshotEdgeHover l` (or r, t, b, now) shows that dot as pointed at, for screenshots.
    @State private var hoverDot: String? = UserDefaults.standard.string(forKey: "screenshotEdgeHover")
    @State private var months: [TimeGridMonth] = []
    @State private var tagIndex = 0
    @State private var thumbs = TimeGridThumbs()
    @State private var covers = TimeGridCovers()
    @State private var matchVersion = 0
    @State private var glowSlug: String?
    @State private var pendingSlug: String?
    /// The full view: the card (index into layout.cards) that fills the frame.
    @State private var full: Int?
    #if DEBUG
    @State private var shotFull = UserDefaults.standard.integer(forKey: "screenshotCalendarFull") > 0
    #endif
    @FocusState private var focused: Bool

    private var homeYear: Int { TimeGridDates.homeWeek().year }

    // MARK: - Frame

    private func frameRect(_ s: CGSize) -> CGRect {
        let t = max(frameTop, topInset + 8)
        return CGRect(x: inset, y: t, width: max(0, s.width - 2 * inset),
                      height: max(0, s.height - bottomReserve - t))
    }

    /// Prototype option 2: the frame line breaks 10pt past its rounded corner; the
    /// window buttons (if any) sit in that gap, then the time pill 12pt after them.
    private var gapStart: CGFloat { openCorner ? inset : inset + radius + 10 }
    private var pillX: CGFloat { gapStart + (windowButtons > 0 ? windowButtons + pillGap : 0) }
    #if os(macOS)
    private let pillGap = StelloLayout.calendarPillGap
    #else
    private let pillGap: CGFloat = 12
    #endif

    private func minK(_ s: CGSize) -> CGFloat {
        let b = layout.bounds.width
        guard b > 0 else { return 0.05 }
        return max(5 / Self.col, min((s.width < 600 ? 56 : 80) / Self.col, s.width * 0.94 / b))
    }

    private func maxK(_ s: CGSize) -> CGFloat { s.width / Self.col * 1.05 }

    private func outK(_ r: CGRect, _ s: CGSize) -> CGFloat {
        s.width < 600 ? 0.3 * s.width / r.width : 0.3 * s.height / r.height
    }

    private func clamped(_ c: TimeGridCamera) -> TimeGridCamera {
        let b = layout.bounds
        guard b.width > 0, size.width > 0 else { return c }
        var c = c
        let ctr = c.centre(size)
        let cx = min(max(ctr.x, b.minX), b.maxX), cy = min(max(ctr.y, b.minY), b.maxY)
        c.x = size.width / 2 - cx * c.k
        c.y = size.height / 2 - cy * c.k
        return c
    }

    // MARK: - Full view (a save fills the inside of the frame; web fillItem)

    private func fullCamera(_ i: Int) -> TimeGridCamera {
        let f = frameRect(size), r = layout.cards[i].rect, s = f.width / max(1, r.width)
        return TimeGridCamera(x: f.minX - r.minX * s, y: f.minY + fullPad(f, r) - r.minY * s, k: s)
    }

    /// A picture shorter than the frame sits in the middle of it, not at the top.
    private func fullPad(_ f: CGRect, _ r: CGRect) -> CGFloat {
        let h = r.height * f.width / max(1, r.width)
        return max(0, ((f.height - h) / 2).rounded())
    }

    /// What shows of the full view: the frame, or less when the image is shorter.
    private func fullClip(_ f: CGRect) -> CGRect {
        guard let i = full, i < layout.cards.count else { return f }
        let r = layout.cards[i].rect, h = r.height * f.width / max(1, r.width)
        return CGRect(x: f.minX, y: f.minY + fullPad(f, r), width: f.width, height: min(f.height, h.rounded()))
    }

    /// A long image scrolls: the camera moves only up and down, between its top and bottom.
    private func clampedFull(_ c: TimeGridCamera) -> TimeGridCamera {
        guard let i = full, i < layout.cards.count else { return c }
        let t = fullCamera(i), r = layout.cards[i].rect, clip = fullClip(frameRect(size))
        let yBottom = clip.maxY - r.maxY * t.k
        return TimeGridCamera(x: t.x, y: min(t.y, max(min(yBottom, t.y), c.y)), k: t.k)
    }

    private var fullScrolls: Bool {
        guard let i = full, i < layout.cards.count else { return false }
        let f = frameRect(size), r = layout.cards[i].rect
        return r.height * f.width / max(1, r.width) > f.height + 1
    }

    private var fullItem: Item? {
        guard let i = full, i < layout.cards.count, layout.cards[i].index < items.count else { return nil }
        return items[layout.cards[i].index]
    }

    private func openFull(_ i: Int, animated: Bool = true) {
        guard i < layout.cards.count, layout.cards[i].index < items.count else { return }
        filled = false
        let first = full == nil
        full = i
        onFullView(items[layout.cards[i].index])
        let target = fullCamera(i)
        // the open details panel follows the save
        if !first, let d = detailsSlug, d != items[layout.cards[i].index].slug { onOpen(items[layout.cards[i].index]) }
        if animated && first { fly(to: target, duration: 0.64) } else { interrupt(); cam = target }
        labelMain = ""; labelWeek = ""
    }

    /// Back to the calendar, the camera where it is.
    private func leaveFull() {
        guard full != nil else { return }
        if let item = fullItem, detailsSlug == item.slug { onOpen(item) }   // closes its details panel
        full = nil
        onFullView(nil)
        updateLabel(force: true)
    }

    private func closeFull() {
        guard let i = full, i < layout.cards.count else { leaveFull(); return }
        let r = layout.cards[i].rect
        let slug = layout.cards[i].index < items.count ? items[layout.cards[i].index].slug : nil
        leaveFull()
        fly(to: clamped(.centred(on: CGPoint(x: r.midX, y: r.midY), k: outK(r, size), size: size)), duration: 0.64) {
            glowSlug = slug
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                if glowSlug == slug { glowSlug = nil }
            }
        }
    }

    /// Newest first, only saves that pass search + filters.
    private var fullOrder: [Int] {
        layout.cards.indices
            .filter { i in
                let idx = layout.cards[i].index
                return idx < items.count && (matches.map { $0.contains(items[idx].slug) } ?? true)
            }
            .sorted { layout.cards[$0].date > layout.cards[$1].date }
    }

    private func stepFull(_ d: Int) {
        guard let i = full else { return }
        let ord = fullOrder
        guard let k = ord.firstIndex(of: i) else { return }
        let j = k - d
        guard j >= 0, j < ord.count else { return }
        openFull(ord[j], animated: false)
    }

    private var sameDay: [Int] {
        guard let i = full, i < layout.cards.count else { return [] }
        let cal = Calendar.current, day = layout.cards[i].date
        return fullOrder.filter { cal.isDate(layout.cards[$0].date, inSameDayAs: day) }
    }

    private static func shortTitle(_ t: String) -> String {
        var t = t
        for sep in [" | ", " • ", " · ", " – ", " — "] { if let r = t.range(of: sep) { t = String(t[..<r.lowerBound]) } }
        t = t.trimmingCharacters(in: .whitespaces)
        return t.count > 44 ? String(t.prefix(42)).replacingOccurrences(of: "\\s+\\S*$", with: "", options: .regularExpression) + "…" : t
    }

    private static func fullDate(_ d: Date) -> String {
        let cal = Calendar.current
        let m = TimeGridDates.months[cal.component(.month, from: d) - 1]
        let y = cal.component(.year, from: d)
        return "\(cal.component(.day, from: d)) \(m)" + (y != cal.component(.year, from: .now) ? " \(y)" : "")
    }

    private static func clock(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// The filled save, drawn as the grid card (its pill, badges and right-click menu),
    /// at its screen size over the calendar.
    @ViewBuilder
    private func fullLayer(_ c: TimeGridCamera) -> some View {
        if let i = full, i < layout.cards.count, let item = fullItem {
            let r = c.toScreen(layout.cards[i].rect)
            ItemCardView(item: item, resolvedColumns: gridColumns, columnWidth: r.width, coverDrawWidth: r.width,
                         fullView: true, onOpen: nil)
                .frame(width: r.width, height: r.height, alignment: .top)
                .offset(x: r.minX, y: r.minY)
        }
    }

    private func fullPill(_ f: CGRect) -> some View {
        let item = fullItem
        let title = Self.shortTitle(item.map { $0.title.isEmpty ? $0.displayLink : $0.title } ?? "")
        let date = full.flatMap { $0 < layout.cards.count ? Self.fullDate(layout.cards[$0].date) : nil } ?? ""
        let round: (String, String, @escaping () -> Void) -> AnyView = { icon, help, act in
            AnyView(Button(action: act) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white).frame(width: 32, height: 32)
                    .background(Circle().fill(.black)).contentShape(Circle())
            }
            .buttonStyle(.plain).help(help))
        }
        return HStack(spacing: 6) {
            round("chevron.left", "Back (Esc)") { closeFull() }
            Menu {
                Section("Saved the same day") {
                    ForEach(sameDay, id: \.self) { j in
                        let idx = layout.cards[j].index
                        Button { if j != full { openFull(j, animated: false) } } label: {
                            Text(Self.shortTitle(items[idx].title.isEmpty ? items[idx].displayLink : items[idx].title))
                            Text(j == full ? "open" : Self.clock(layout.cards[j].date))
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(title)
                    if !date.isEmpty { Text("· \(date)").opacity(0.6) }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).opacity(0.7)
                }
                .font(.karst(size: 13))
                .lineLimit(1)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(Capsule().fill(.black))
                .contentShape(Capsule())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            round("chevron.left", "Older (←)") { stepFull(-1) }
            round("chevron.right", "Newer (→)") { stepFull(1) }
        }
        .frame(maxWidth: max(0, size.width - pillX - inset), alignment: .leading)
        .offset(x: pillX, y: f.minY + 0.5 - 16)
    }

    private func fillCamera() -> TimeGridCamera {
        let f = frameRect(size), h = layout.headerRect
        let s = f.width / h.width
        return TimeGridCamera(x: f.minX - h.minX * s, y: f.minY - h.minY * s, k: s)
    }

    // MARK: - Body

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: nil, paused: motion == nil)) { tl in
                stage(cam: currentCam(at: tl.date), size: geo.size)
            }
            .onAppear { size = geo.size; relayout() }
            .onChange(of: geo.size) { _, s in size = s; relayout() }
        }
        .onChange(of: items.count) { _, _ in relayout() }
        .onChange(of: items.first?.id) { _, _ in relayout() }
        // A saved date can change without the count or the newest save changing; a
        // save re-checks the dates (relayout skips when nothing moved). Not in body:
        // folding 10k dates on every body pass slowed panning (10k check p95 63 ms).
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave).debounce(for: .milliseconds(300), scheduler: RunLoop.main)) { _ in relayout() }
        .onChange(of: matches) { _, _ in matchVersion &+= 1; updateLabel(force: true) }
        .onChange(of: fullStep) { _, st in
            guard let st else { return }
            if st.delta == 0 { closeFull() } else { stepFull(st.delta) }
        }
        .task(id: items.count) { await refreshMonths() }
        #if DEBUG
        .onAppear { installScaleCheck() }
        #endif
        .task { await rotateTaglines() }
    }

    @ViewBuilder
    private func stage(cam c: TimeGridCamera, size s: CGSize) -> some View {
        let f = frameRect(s)
        let view = c.toWorld(CGRect(origin: .zero, size: s).insetBy(dx: -200, dy: -200))
        let inView = layout.cards(in: view)
        let painting = full == nil && (c.k * Self.col < Self.paintColumn || inView.count > Self.cardCap)
        let _ = thumbs.version
        let _ = covers.version
        let _ = painting ? (c.k * Self.col >= 10 ? requestThumbs(inView) : ()) : requestCovers(inView, k: c.k)
        ZStack(alignment: .topLeading) {
            // One full-screen canvas (each one costs a screen-size surface): world,
            // brackets and the Stello title; the frame is a plain shape over the cards.
            Canvas { ctx, _ in
                drawWorld(ctx, c, s, painting: painting, inView: inView)
                drawOverlay(ctx, c, s, f)
            }
            .allowsHitTesting(false)
            if !painting { cardsLayer(inView, c) } else { a11yList(inView) }
            if full != nil { fullLayer(c) }
            if !filled && full == nil {
                framePath(f)
                    .stroke(live ? theme.accentColor : theme.textPrimary.opacity(0.16), lineWidth: live ? 2 : 1)
                    .allowsHitTesting(false)
            }
            if !filled && full == nil {
                edgeDots(c, s, f)
                topPill(f)
            }
        }
        .frame(width: s.width, height: s.height, alignment: .topLeading)
        .clipShape(TimeGridClip(rect: full != nil ? fullClip(f) : filled ? f : CGRect(origin: .zero, size: s),
                                 radius: filled || full != nil ? radius : 0))
        // the full view's pill sits on the frame line, half outside the clip
        .overlay(alignment: .topLeading) { if full != nil { fullPill(f) } }
        // Mac full view: a black pill behind the window buttons, like the pills beside
        // them, so they read over a white picture.
        .overlay(alignment: .topLeading) {
            if full != nil, openCorner {
                Capsule().fill(.black)
                    .frame(width: windowButtons + 16, height: 32)
                    .offset(x: gapStart - 8, y: f.minY + 0.5 - 16)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .gesture(panGesture)
        .simultaneousGesture(pinchGesture)
        .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { doubleTap(at: $0.location) })
        #if os(macOS)
        .background { CanvasScrollMonitor { e, p in scroll(e, at: p) } }
        #endif
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { key($0) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your saves as a calendar: one column per day, weeks in rows")
    }

    // MARK: - Cards

    private func zoomBucket(_ k: CGFloat) -> CGFloat {
        [0.5, 1, 2, 4, 8].first { $0 >= k } ?? 8
    }

    /// Zoom rounded up in steps of about 1.2x: covers decode for the size they are
    /// drawn at on screen, and a small zoom change reuses the bitmap.
    private func drawZoom(_ k: CGFloat) -> CGFloat {
        guard k > 0 else { return 1 }
        return pow(1.2, (log(k) / log(1.2) - 1e-6).rounded(.up))
    }

    static func layoutZoom(_ k: CGFloat) -> CGFloat {
        guard k > 0 else { return 1 }
        return pow(1.04, (log(k) / log(1.04)).rounded())
    }

    /// Far out the cards paint into the canvas, so VoiceOver gets a list of the saves
    /// in view instead, oldest first (web `#tg-list`). Activating one opens its full view.
    private func a11yList(_ vis: [Int]) -> some View {
        let ids = vis.filter { layout.cards[$0].index < items.count }
            .sorted { layout.cards[$0].date < layout.cards[$1].date }.prefix(60)
        return Color.clear
            .allowsHitTesting(false)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Saves in view, oldest first")
            .accessibilityChildren {
                ForEach(Array(ids), id: \.self) { i in
                    let item = items[layout.cards[i].index]
                    Button(Self.shortTitle(item.title.isEmpty ? (item.domain ?? "Untitled") : item.title)
                           + ", " + Self.fullDate(layout.cards[i].date)) { openFull(i) }
                }
            }
    }

    private func cardsLayer(_ vis: [Int], _ c: TimeGridCamera) -> some View {
        let bucket = zoomBucket(c.k)
        let drawWidth = Self.col * drawZoom(c.k)
        let overlays = c.k * Self.col >= 120
        // Cards are laid out at (about) their screen size, so the old card's title,
        // URL pill and badges keep their normal size at any zoom. k0 moves in 4%
        // steps: a pan reuses the layer (Equatable token); a pinch re-lays it only
        // every few frames, and the leftover scale is never more than 2%.
        let k0 = Self.layoutZoom(c.k)
        var shown: [Int] = []
        var placed: [TimeGridPlaced] = []
        for i in vis {
            let card = layout.cards[i]
            guard card.index < items.count else { continue }
            let item = items[card.index]
            // A card shows once its cover is decoded off the main thread; until then
            // the world layer draws its colour block.
            guard let id = itemID(card.index), covers.ready(id, width: drawWidth) else { continue }
            shown.append(i)
            let r = card.rect
            placed.append(TimeGridPlaced(item: item, rect: CGRect(x: r.minX * k0, y: r.minY * k0, width: r.width * k0, height: r.height * k0),
                                         miss: matches.map { !$0.contains(item.slug) } ?? false,
                                         glow: glowSlug == item.slug))
        }
        return TimeGridCards(
            placed: placed,
            token: TimeGridCards.Token(ids: shown, bucket: bucket, k0: k0, drawWidth: drawWidth, overlays: overlays,
                                       matchVersion: matchVersion,
                                       glow: glowSlug, year: year, count: items.count),
            columnWidth: Self.col * k0,
            drawWidth: drawWidth,
            overlays: overlays,
            gridColumns: gridColumns,
            onOpen: onOpen
        )
        .equatable()
        .scaleEffect(c.k / k0, anchor: .topLeading)
        .offset(x: c.x, y: c.y)
    }

    private func requestCovers(_ inView: [Int], k: CGFloat) {
        let width = Self.col * drawZoom(k), scale = displayScale
        var want: [(UUID, Item)] = []
        for i in inView {
            let idx = layout.cards[i].index
            guard let id = itemID(idx) else { continue }
            if covers.needs(id, width: width), idx < items.count {
                want.append((id, items[idx])); if want.count >= 96 { break }
            }
        }
        guard !want.isEmpty else { return }
        let container = context.container
        Task { @MainActor in covers.load(want, columnWidth: width, scale: scale, container: container) }
    }

    private func itemID(_ idx: Int) -> UUID? {
        idx < ids.count ? ids[idx] : (idx < items.count ? items[idx].id : nil)
    }

    private func requestThumbs(_ inView: [Int]) {
        var want: [UUID] = []
        for i in inView {
            let idx = layout.cards[i].index
            guard let id = itemID(idx) else { continue }
            if thumbs.needs(id) { want.append(id); if want.count >= 96 { break } }
        }
        guard !want.isEmpty else { return }
        let container = context.container
        Task { @MainActor in thumbs.load(want, container: container) }
    }

    // MARK: - Drawing

    private func drawWorld(_ ctx: GraphicsContext, _ c: TimeGridCamera, _ s: CGSize, painting: Bool, inView: [Int]) {
        if layout.hasStello {
            let r = c.toScreen(layout.headerRect)
            ctx.fill(Path(roundedRect: r, cornerRadius: filled ? 0 : 6 * c.k), with: .color(theme.accentColor))
        }
        if !painting {
            let view = c.toWorld(CGRect(origin: .zero, size: s))
            for i in layout.empties(in: view) {
                let e = layout.empties[i]
                ctx.fill(Path(roundedRect: c.toScreen(e.rect), cornerRadius: 2 * c.k),
                         with: .color(theme.textPrimary.opacity(e.future ? 0.05 : 0.09)))
            }
            for i in inView {
                let card = layout.cards[i]
                guard card.index < items.count, let id = itemID(card.index),
                      !covers.ready(id, width: Self.col * drawZoom(c.k)) else { continue }
                var g = ctx
                if let m = matches, !m.contains(items[card.index].slug) { g.opacity = 0.12 }
                let r = c.toScreen(card.rect)
                if let img = thumbs.image(id) {
                    g.draw(Image(decorative: img, scale: 1), in: r)
                } else {
                    g.fill(Path(roundedRect: r, cornerRadius: 4 * c.k), with: .color(colors[card.index] ?? theme.surfaceRaised))
                }
            }
            return
        }
        for i in inView {
            let card = layout.cards[i]
            let r = c.toScreen(card.rect)
            guard r.maxX > 0, r.minX < s.width, r.maxY > 0, r.minY < s.height, card.index < items.count else { continue }
            let item = items[card.index]
            var g = ctx
            if let m = matches, !m.contains(item.slug) { g.opacity = 0.12 }
            // Under 10pt a picture reads as its colour anyway, and each one drawn costs a texture.
            if r.width >= 10, let id = itemID(card.index), let img = thumbs.image(id) {
                g.draw(Image(decorative: img, scale: 1), in: r)
            } else {
                g.fill(Path(r), with: .color(colors[card.index] ?? theme.surfaceRaised))
            }
        }
    }

    private enum LabelMode { case day, week, month }

    private func labelMode(_ c: TimeGridCamera, _ s: CGSize) -> LabelMode {
        let weeks = s.width / ((7 * Self.col + 7 * TimeGridLayout.gap) * c.k)
        return weeks <= 1.15 ? .day : weeks <= 4.6 ? .week : .month
    }

    private func drawOverlay(_ ctx: GraphicsContext, _ c: TimeGridCamera, _ s: CGSize, _ f: CGRect) {
        if !filled { drawBrackets(ctx, c, s, f) }
        drawStelloTitle(ctx, c, s)
    }

    private func drawBrackets(_ ctx: GraphicsContext, _ c: TimeGridCamera, _ s: CGSize, _ f: CGRect) {
        let mode = labelMode(c, s)
        let line = theme.textPrimary.opacity(0.45 * 0.5)
        for g in layout.groups {
            let on: Bool
            switch g.kind {
            case .day: on = mode == .day
            case .week: on = mode == .week || mode == .day
            case .month: on = mode == .month
            }
            guard on else { continue }
            let p = c.toScreen(CGPoint(x: g.x, y: g.top))
            let w = g.width * c.k
            var y0 = p.y, y1 = c.toScreen(CGPoint(x: g.x, y: g.bottom)).y
            if g.kind == .day { y0 -= 4; y1 = y0 } else { y0 -= mode == .day ? 26 : 6; y1 += 6 }
            guard p.x < s.width, p.x + w > 0, y0 - 20 < s.height, y1 > 0 else { continue }
            ctx.fill(Path(CGRect(x: p.x, y: y0, width: w, height: 1)), with: .color(line))
            if g.kind != .day { ctx.fill(Path(CGRect(x: p.x, y: y1, width: w, height: 1)), with: .color(line)) }
            guard w >= 44 else { continue }
            let size: CGFloat = g.kind == .day ? 11 : g.kind == .week ? 12 : 13
            let color = g.kind == .day ? theme.textDim.opacity(0.5) : theme.textPrimary.opacity(0.5)
            let text = ctx.resolve(Text(g.text).font(.karst(size: size)).foregroundStyle(color))
            let topIn = y0 - 18 >= f.minY && y0 <= f.maxY
            let botIn = y1 >= f.minY && y1 + 18 <= f.maxY
            let at: CGPoint?
            let anchor: UnitPoint
            if g.kind == .day || topIn { at = CGPoint(x: p.x, y: y0 - 5); anchor = .bottomLeading }
            else if botIn { at = CGPoint(x: p.x, y: y1 + 5); anchor = .topLeading }
            else { at = nil; anchor = .topLeading }
            guard let at else { continue }
            var g2 = ctx
            g2.clip(to: Path(CGRect(x: p.x, y: at.y - 24, width: w - 6, height: 48)))
            g2.draw(text, at: at, anchor: anchor)
        }
    }

    private func drawStelloTitle(_ ctx: GraphicsContext, _ c: TimeGridCamera, _ s: CGSize) {
        guard layout.hasStello else { return }
        let r = c.toScreen(layout.headerRect), k = c.k
        guard r.maxX > 0, r.minX < s.width, r.maxY > 0, r.minY < s.height else { return }
        let ink = theme.accentContrast
        // World units (the card is 200 wide), same as web: title 11, count 3, padding 4.
        let title = ctx.resolve(Text("Stello").font(.karst(size: 11 * k)).tracking(-0.03 * 11 * k).foregroundStyle(ink))
        let ts = title.measure(in: CGSize(width: CGFloat.infinity, height: .infinity))
        let base = CGPoint(x: r.minX + 4 * k, y: r.maxY - 4 * k + ts.height * 0.12)
        ctx.draw(title, at: base, anchor: .bottomLeading)
        let count = ctx.resolve(Text("\(libraryCount)").font(.karst(size: 3 * k)).foregroundStyle(ink.opacity(0.55)))
        ctx.draw(count, at: CGPoint(x: base.x + ts.width + 0.75 * k, y: base.y - ts.height * 0.82), anchor: .topLeading)
        if 3 * k >= 9 {
            let tag = ctx.resolve(Text(Self.taglines[tagIndex % Self.taglines.count])
                .font(.karst(size: 3 * k)).foregroundStyle(ink.opacity(0.55)))
            ctx.draw(tag, at: CGPoint(x: r.maxX - 4 * k, y: r.maxY - 4 * k), anchor: .bottomTrailing)
        }
    }

    private func framePath(_ f: CGRect) -> Path {
        let l = f.minX + 0.5, t = f.minY + 0.5, r = f.maxX - 0.5, b = f.maxY - 0.5, rad = radius
        let g0 = gapStart - 6, g1 = pillX - 6 + pillWidth + 12
        var p = Path()
        p.move(to: CGPoint(x: g1, y: t))
        p.addArc(tangent1End: CGPoint(x: r, y: t), tangent2End: CGPoint(x: r, y: b), radius: rad)
        p.addArc(tangent1End: CGPoint(x: r, y: b), tangent2End: CGPoint(x: l, y: b), radius: rad)
        p.addArc(tangent1End: CGPoint(x: l, y: b), tangent2End: CGPoint(x: l, y: t), radius: rad)
        if openCorner {
            // The left side stops below the window buttons (their radius + 6).
            p.addLine(to: CGPoint(x: l, y: t + 13))
            return p
        }
        p.addArc(tangent1End: CGPoint(x: l, y: t), tangent2End: CGPoint(x: r, y: t), radius: rad)
        p.addLine(to: CGPoint(x: g0, y: t))
        return p
    }

    // MARK: - Top pill + jump menu

    private func topPill(_ f: CGRect) -> some View {
        Menu {
            if let r = TimeGridResume.load() {
                Button { goResume(r) } label: { Text("Resume"); Text(r.title) }
            }
            Button { goRecent(fill: false) } label: { Text("Recent"); Text("\(libraryCount) saves") }
            ForEach(menuYears) { y in
                Section(y.year == TimeGridDates.year(.now) ? "This year" : String(y.year)) {
                    ForEach(y.months) { m in
                        Button { jump(to: m) } label: { Text(TimeGridDates.months[m.month]); Text("\(m.count)") }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(labelMain.isEmpty ? "Stello" : labelMain)
                if !labelWeek.isEmpty { Text("· \(labelWeek)").opacity(0.6) }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).opacity(0.7)
            }
            .font(.karst(size: 13))
            .lineLimit(1)
            .foregroundStyle(live ? theme.accentContrast : .white)
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(Capsule().fill(live ? theme.accentColor : .black))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pillWidth = $0 }
        .help("Go to a time")
        .offset(x: pillX, y: f.minY + 0.5 - 16)   // centred on the 1pt line
    }

    private struct MenuYear: Identifiable {
        let year: Int
        var months: [TimeGridMonth]
        var id: Int { year }
    }

    private var menuYears: [MenuYear] {
        var out: [MenuYear] = []
        for m in months {
            if out.last?.year == m.year { out[out.count - 1].months.append(m) } else { out.append(MenuYear(year: m.year, months: [m])) }
        }
        return out
    }

    // MARK: - Edge dots

    private struct EdgeDot: Identifiable {
        let id: String
        let point: CGPoint
        let text: String
        let target: CGPoint?
        let now: Bool
        /// Which frame edge it sits on: l, r, t or b (where its label opens).
        var side: String { now ? nowSide : id }
        var nowSide = "b"
    }

    /// A dot on a frame edge sits centred on the 1pt line, which is drawn half a
    /// point inside the frame rect.
    private func onLine(_ p: CGPoint, _ f: CGRect) -> CGPoint {
        var q = p
        if abs(q.x - f.minX) < 1 { q.x = f.minX + 0.5 } else if abs(q.x - f.maxX) < 1 { q.x = f.maxX - 0.5 }
        if abs(q.y - f.minY) < 1 { q.y = f.minY + 0.5 } else if abs(q.y - f.maxY) < 1 { q.y = f.maxY - 0.5 }
        return q
    }

    private func edgeDotList(_ c: TimeGridCamera, _ s: CGSize, _ f: CGRect) -> [EdgeDot] {
        let mode = labelMode(c, s)
        let kind: TimeGridLayout.Kind = mode == .month ? .month : .week
        let list = layout.groups.filter { $0.kind == kind }
        var dots: [EdgeDot] = []
        let probes: [(String, CGPoint)] = [("l", CGPoint(x: f.minX - 8, y: f.midY)), ("r", CGPoint(x: f.maxX + 8, y: f.midY)),
                                           ("t", CGPoint(x: f.midX, y: f.minY - 8)), ("b", CGPoint(x: f.midX, y: f.maxY + 8))]
        for (side, probe) in probes {
            let w = c.toWorld(probe)
            var best: (g: TimeGridLayout.Group, x0: CGFloat, x1: CGFloat, y0: CGFloat, y1: CGFloat)?
            var bs = CGFloat.infinity
            for g in list {
                let x0 = g.x * c.k + c.x, x1 = x0 + g.width * c.k
                let y0 = g.top * c.k + c.y, y1 = g.bottom * c.k + c.y
                if (side == "l" && x0 >= f.minX) || (side == "r" && x1 <= f.maxX)
                    || (side == "t" && y0 >= f.minY) || (side == "b" && y1 <= f.maxY) { continue }
                let dx = max(0, g.x - w.x, w.x - (g.x + g.width)), dy = max(0, g.top - w.y, w.y - g.bottom)
                let sc = side == "l" || side == "r" ? dx + dy * 3 : dy + dx * 3
                if sc < bs { bs = sc; best = (g, x0, x1, y0, y1) }
            }
            guard let b = best else { continue }
            let cy = max(f.minY + 40, min(f.maxY - 40, (max(b.y0, f.minY) + min(b.y1, f.maxY)) / 2))
            let cx = max(f.minX + 80, min(f.maxX - 80, (max(b.x0, f.minX) + min(b.x1, f.maxX)) / 2))
            let pt: CGPoint
            let arrow: String
            switch side {
            case "l": pt = CGPoint(x: f.minX, y: cy); arrow = "← \(b.g.short)"
            case "r": pt = CGPoint(x: f.maxX, y: cy); arrow = "\(b.g.short) →"
            case "t": pt = CGPoint(x: cx, y: f.minY); arrow = "↑ \(b.g.short)"
            default: pt = CGPoint(x: cx, y: f.maxY); arrow = "↓ \(b.g.short)"
            }
            if side == "t", pt.x < pillX + pillWidth + 24 { continue }
            dots.append(EdgeDot(id: side, point: onLine(pt, f), text: arrow,
                                target: CGPoint(x: b.g.x + b.g.width / 2, y: (b.g.top + b.g.bottom) / 2), now: false))
        }
        // Recent: the Stello card, when it's off screen (or another year is showing).
        var sx = s.width / 2, sy: CGFloat = -1e6, visible = false
        if year == homeYear && layout.hasStello {
            let r = c.toScreen(layout.headerRect)
            sx = r.midX; sy = r.midY
            visible = r.maxX > 0 && r.minX < s.width && r.maxY > 0 && r.minY < s.height
        }
        if !visible {
            let cx = f.midX, cy = f.midY, dx = sx - cx, dy = sy - cy
            let kx = (f.width / 2) / max(abs(dx), 1e-6), ky = (f.height / 2) / max(abs(dy), 1e-6), kk = min(kx, ky)
            var x = cx + dx * kk, y = cy + dy * kk
            if kx < ky { y = max(f.minY + 24, min(f.maxY - 24, y)) } else { x = max(f.minX + 24, min(f.maxX - 24, x)) }
            if ky <= kx, dy < 0 { x = max(x, pillX + pillWidth + 24) }
            let side = kx < ky ? (dx < 0 ? "l" : "r") : (dy < 0 ? "t" : "b")
            dots.append(EdgeDot(id: "now", point: onLine(CGPoint(x: x, y: y), f), text: "Recent · back to Stello", target: nil, now: true, nowSide: side))
        }
        return dots
    }

    private func edgeDots(_ c: TimeGridCamera, _ s: CGSize, _ f: CGRect) -> some View {
        let dotColor = live ? theme.accentColor : theme.textDim
        return ZStack(alignment: .topLeading) {
            ForEach(edgeDotList(c, s, f)) { d in
                Button {
                    if let t = d.target { fly(to: clamped(.centred(on: t, k: cam.k, size: size)), duration: 0.7) } else { goRecent(fill: false) }
                } label: {
                    ZStack {
                        Circle().fill(dotColor).frame(width: 8, height: 8)
                        if d.now { Circle().stroke(dotColor.opacity(0.5), lineWidth: 1.5).frame(width: 16, height: 16) }
                    }
                    .scaleEffect(hoverDot == d.id ? 1.35 : 1)
                    .animation(.easeOut(duration: 0.15), value: hoverDot == d.id)
                    .frame(width: 24, height: 24)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                // Prototype: pointing at a dot grows it and shows where it goes, in a black pill.
                .onHover { inside in if inside { hoverDot = d.id } else if hoverDot == d.id { hoverDot = nil } }
                .overlay { edgeDotLabel(d).opacity(hoverDot == d.id ? 1 : 0).animation(.easeOut(duration: 0.12), value: hoverDot == d.id) }
                .accessibilityLabel(d.text)
                .offset(x: d.point.x - 12, y: d.point.y - 12)
            }
        }
    }

    /// The dot's label: beside it on the left and right edges, under or over it on the top and bottom.
    private func edgeDotLabel(_ d: EdgeDot) -> some View {
        let text = Text(d.text).font(.karst(size: 11)).foregroundStyle(.white).lineLimit(1).fixedSize()
            .padding(.horizontal, 8).frame(height: 20).background(Capsule().fill(.black))
        let off: CGSize
        let align: Alignment
        switch d.side {
        case "l": off = CGSize(width: 12 + 12, height: 0); align = .leading
        case "r": off = CGSize(width: -12 - 12, height: 0); align = .trailing
        case "t": off = CGSize(width: 0, height: 10 + 12 + 10); align = .center
        default: off = CGSize(width: 0, height: -10 - 12 - 10); align = .center
        }
        return text
            .frame(width: 0, height: 0, alignment: align)
            .frame(width: 24, height: 24)
            .offset(off)
            .allowsHitTesting(false)
    }

    // MARK: - Camera motion

    private func currentCam(at date: Date) -> TimeGridCamera {
        guard let m = motion else { return cam }
        let t = max(0, date.timeIntervalSince(m.start))
        switch m.kind {
        case let .fly(a, b):
            let u = min(1, t / max(m.duration, 0.001))
            let e = u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2
            let k = exp(log(a.k) + (log(b.k) - log(a.k)) * e)
            return TimeGridCamera(x: a.x + (b.x - a.x) * e, y: a.y + (b.y - a.y) * e, k: k)
        case let .glide(a, v):
            let tt = min(t, m.duration)
            let f = (1 - exp(-TimeGridMotion.friction * tt)) / TimeGridMotion.friction
            return clamped(TimeGridCamera(x: a.x + v.dx * f, y: a.y + v.dy * f, k: a.k))
        }
    }

    private func start(_ m: TimeGridMotion) {
        motion = m
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(m.duration))
            guard motion?.id == m.id else { return }
            cam = currentCam(at: m.start.addingTimeInterval(m.duration))
            motion = nil
            settled()
        }
    }

    private func interrupt() {
        guard motion != nil else { return }
        cam = currentCam(at: .now)
        motion = nil
    }

    private func fly(to target: TimeGridCamera, duration: Double = 0.52, then done: (() -> Void)? = nil) {
        interrupt()
        let d = reduceMotion ? 0.01 : duration
        start(TimeGridMotion(kind: .fly(from: cam, to: target), start: .now, duration: d))
        if let done {
            Task { @MainActor in try? await Task.sleep(for: .seconds(d)); done() }
        }
    }

    private func glide(_ v: CGVector) {
        let speed = hypot(v.dx, v.dy)
        guard speed > 60, !reduceMotion else { settled(); return }
        let d = log(speed / 12) / TimeGridMotion.friction
        start(TimeGridMotion(kind: .glide(from: cam, velocity: v), start: .now, duration: d))
    }

    private func pulse() {
        live = true
        liveToken &+= 1
        let token = liveToken
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            if liveToken == token { live = false }
        }
        if Date.now.timeIntervalSince(lastLabelAt) > 0.25 { updateLabel() }
    }

    private func settled() {
        updateLabel(force: true)
        growWindowIfNeeded()
        settleToken &+= 1
        let token = settleToken
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            if settleToken == token { noteResume() }
        }
    }

    // MARK: - Stello fill

    private func fill(animated: Bool) {
        guard layout.hasStello else { return }
        filled = true
        let target = fillCamera()
        if animated { fly(to: target, duration: 0.64) } else { interrupt(); cam = target }
    }

    private func zoomOutStello() {
        filled = false
        fly(to: .centred(on: .zero, k: outK(layout.headerRect, size), size: size), duration: 0.64)
    }

    private func snapFill(after delay: Double = 0) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard !filled, full == nil, motion == nil, panStart == nil, pinchStart == nil, size.width > 0 else { return }
            let ctr = cam.centre(size)
            if layout.hasStello, layout.header.width * cam.k / size.width >= 0.85, hypot(ctr.x, ctr.y) < layout.header.width {
                fill(animated: true); return
            }
            guard Self.col * cam.k / size.width >= 0.85 else { return }
            let view = cam.toWorld(CGRect(origin: .zero, size: size))
            if let i = layout.cards(in: view).min(by: { hypot(layout.cards[$0].rect.midX - ctr.x, layout.cards[$0].rect.midY - ctr.y)
                                                      < hypot(layout.cards[$1].rect.midX - ctr.x, layout.cards[$1].rect.midY - ctr.y) }) {
                openFull(i)
            }
        }
    }

    private func goRecent(fill wantsFill: Bool) {
        if year != homeYear { setYear(homeYear) }
        guard layout.hasStello else { return }
        filled = false
        if wantsFill { fill(animated: true); return }
        let k = outK(layout.headerRect, size)
        fly(to: .centred(on: .zero, k: min(cam.k, k), size: size), duration: 0.7)
    }

    // MARK: - Gestures

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { v in
                if pinchStart != nil { return }
                if panStart == nil {
                    interrupt(); panStart = cam; filled = false; focused = true
                    // a long save scrolls up and down; a sideways drag goes back to the calendar
                    if full != nil && !(fullScrolls && abs(v.translation.height) > abs(v.translation.width)) { leaveFull() }
                }
                guard let s = panStart else { return }
                var c = s
                c.y += v.translation.height
                if full != nil { cam = clampedFull(c); return }
                c.x += v.translation.width
                cam = clamped(c)
                pulse()
            }
            .onEnded { v in
                guard panStart != nil else { return }
                panStart = nil
                if full != nil { return }
                var vel = CGVector(dx: v.velocity.width, dy: v.velocity.height)
                let sp = hypot(vel.dx, vel.dy)
                if sp > 3200 { vel.dx *= 3200 / sp; vel.dy *= 3200 / sp }
                glide(vel)
            }
    }

    private var pinchGesture: some Gesture {
        MagnifyGesture()
            .onChanged { v in
                if pinchStart == nil { interrupt(); pinchStart = cam; panStart = nil; filled = false; leaveFull() }
                guard let s = pinchStart else { return }
                var c = s
                c.zoom(to: min(maxK(size), max(minK(size), s.k * v.magnification)), anchor: v.startLocation)
                cam = clamped(c)
                pulse()
            }
            .onEnded { _ in
                pinchStart = nil
                settled()
                snapFill(after: 0.06)
            }
    }

    private func doubleTap(at p: CGPoint) {
        interrupt()
        if filled { zoomOutStello(); return }
        if full != nil { closeFull(); return }
        let w = cam.toWorld(p)
        if layout.hasStello, layout.headerRect.contains(w) { fill(animated: true); return }
        if let i = layout.card(at: w), layout.cards[i].index < items.count { openFull(i) }
    }

    #if os(macOS)
    /// Trackpad two-finger scroll and the mouse wheel pan; ⌘ or ⌃ + scroll zooms at the pointer.
    private func scroll(_ e: NSEvent, at p: CGPoint) {
        interrupt()
        var c = cam
        if full != nil, !(e.modifierFlags.contains(.command) || e.modifierFlags.contains(.control)) {
            let m: CGFloat = e.hasPreciseScrollingDeltas ? 1 : 10
            if fullScrolls, abs(e.scrollingDeltaY) >= abs(e.scrollingDeltaX) { c.y += e.scrollingDeltaY * m; cam = clampedFull(c); return }
            if abs(e.scrollingDeltaX) < 2 { return }
            leaveFull()
        }
        if e.modifierFlags.contains(.command) || e.modifierFlags.contains(.control) {
            leaveFull()
            let dy = e.hasPreciseScrollingDeltas ? e.scrollingDeltaY : e.scrollingDeltaY * 8
            c.zoom(to: min(maxK(size), max(minK(size), c.k * exp(dy * 0.01))), anchor: p)
        } else {
            filled = false
            let m: CGFloat = e.hasPreciseScrollingDeltas ? 1 : 10
            var dx = e.scrollingDeltaX * m, dy = e.scrollingDeltaY * m
            if e.modifierFlags.contains(.shift) && dx == 0 { dx = dy; dy = 0 }
            c.x += dx
            c.y += dy
        }
        cam = clamped(c)
        pulse()
        settleToken &+= 1
        let token = settleToken
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            if settleToken == token { settled(); snapFill() }
        }
    }
    #endif

    private func key(_ press: KeyPress) -> KeyPress.Result {
        let step: CGFloat = 240
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        func move(_ dx: CGFloat, _ dy: CGFloat) {
            if full != nil {
                if fullScrolls, dx == 0 { cam = clampedFull(TimeGridCamera(x: cam.x, y: cam.y + dy, k: cam.k)) }
                return
            }
            filled = false
            var c = currentCam(at: .now)
            c.x += dx; c.y += dy
            fly(to: clamped(c), duration: 0.24)
        }
        switch press.key {
        case .escape:
            if full != nil { closeFull(); return .handled }
            if filled { zoomOutStello(); return .handled }
            return .ignored
        case .leftArrow where full != nil: stepFull(-1)
        case .rightArrow where full != nil: stepFull(1)
        case .return where full != nil, .space where full != nil: if let item = fullItem { onOpen(item) }
        case .upArrow: move(0, step)
        case .downArrow: move(0, -step)
        case .leftArrow: move(step, 0)
        case .rightArrow: move(-step, 0)
        case .home: goRecent(fill: true)
        default:
            switch press.characters {
            case "h", "H": goRecent(fill: true)
            case "+", "=":
                interrupt(); filled = false; leaveFull()
                var c = cam; c.zoom(to: min(maxK(size), c.k * 1.25), anchor: centre); cam = clamped(c)
                settled(); snapFill(after: 0.2)
            case "-", "_":
                interrupt(); filled = false; leaveFull()
                var c = cam; c.zoom(to: max(minK(size), c.k / 1.25), anchor: centre); cam = clamped(c)
                settled()
            default: return .ignored
            }
        }
        return .handled
    }

    // MARK: - Layout

    /// Every saved date folded into one number, so a card moves when its date
    /// changes (count and newest id alone miss an edit). Read only in relayout.
    private var datesKey: Int {
        items.reduce(0) { $0 &* 31 &+ Int($1.addedAt.timeIntervalSince1970) }
    }

    private func relayout() {
        guard size.width > 0, size.height > 0 else { return }
        let key = "\(year):\(items.count):\(items.first?.id.uuidString ?? ""):\(datesKey):\(Int(size.width))x\(Int(size.height)):\(Int(topInset)):\(Int(bottomReserve))"
        guard key != layoutKey else { return }
        let sizeChanged = layoutSize != size
        let keepFull = full.flatMap { $0 < layout.cards.count ? layout.cards[$0].index : nil }
            .flatMap { $0 < ids.count ? ids[$0] : nil }
        layoutSize = size
        layoutKey = key
        var entries: [TimeGridLayout.Entry] = []
        var tints: [Int: Color] = [:]
        for (i, item) in items.enumerated() where TimeGridDates.isoWeek(item.addedAt).year == year {
            let aspect = item.coverAspect
            let h = aspect > 0 ? (Self.col / CGFloat(aspect)).rounded() : 140   // a card with no cover aspect (the old grid's fallback)
            entries.append(.init(index: i, date: item.addedAt, height: h))
            if let tag = item.tags.filter({ $0.category == "color" }).max(by: { $0.weight < $1.weight }),
               let color = ItemCardView.namedColor(tag.name) { tints[i] = color }
        }
        let f = frameRect(size)
        #if DEBUG
        let started = Date()
        defer {
            if ScaleCheck.isEnabled, items.count >= ScaleCheck.itemCount {
                ScaleCheck.gridRefreshSeconds = max(ScaleCheck.gridRefreshSeconds ?? 0, Date().timeIntervalSince(started))
            }
        }
        #endif
        layout = TimeGridLayout(entries: entries, year: year, now: .now, frameSize: f.size)
        colors = tints
        ids = items.map(\.id)
        if !placed {
            placed = true
            if layout.hasStello { fill(animated: false) } else { filled = false; cam = .centred(on: .zero, k: minK(size), size: size) }
            #if DEBUG
            // Screenshot runs: `-screenshotCalendarZoom 0.6` starts zoomed out around Stello.
            let shotZoom = UserDefaults.standard.double(forKey: "screenshotCalendarZoom")
            // `-screenshotCalendarPanY 1500`: and that far down from it (world points).
            let panY = CGFloat(UserDefaults.standard.double(forKey: "screenshotCalendarPanY"))
            if shotZoom > 0 { filled = false; cam = .centred(on: CGPoint(x: 0, y: panY), k: CGFloat(shotZoom), size: size) }
            #endif
            updateLabel(force: true)
        } else if let keepFull {
            // the same save stays open after a resize (or a new save landing elsewhere)
            if let ci = layout.cards.indices.first(where: { layout.cards[$0].index < ids.count && ids[layout.cards[$0].index] == keepFull }) {
                full = ci; cam = fullCamera(ci)
            } else { leaveFull() }
        } else if filled {
            fill(animated: false)
        } else if sizeChanged {
            cam = clamped(cam)
        }
        #if DEBUG
        // `-screenshotCalendarFull 1`: opens the newest save's full view once saves are in.
        if shotFull, let i = fullOrder.first { shotFull = false; openFull(i, animated: false) }
        #endif
        if let slug = pendingSlug, let idx = items.firstIndex(where: { $0.slug == slug }) {
            pendingSlug = nil
            if TimeGridDates.isoWeek(items[idx].addedAt).year != year { setYear(TimeGridDates.isoWeek(items[idx].addedAt).year) }
            flyToItem(at: idx)
        } else {
            updateLabel(force: true)
        }
    }

    private func setYear(_ y: Int) {
        guard y != year else { return }
        leaveFull()
        if y != homeYear { libraryWindow?.loadAll() }
        year = y
        layoutKey = ""
        relayout()
        if y != homeYear {
            filled = false
            interrupt()
            cam = clamped(.centred(on: .zero, k: max(minK(size), cam.k), size: size))
        }
        labelMain = ""
        updateLabel(force: true)
    }

    private func flyToItem(at idx: Int) {
        guard let ci = layout.cardOfItem[idx] else { return }
        let card = layout.cards[ci]
        let slug = items[idx].slug
        filled = false
        fly(to: clamped(.centred(on: CGPoint(x: card.rect.midX, y: card.rect.midY), k: outK(card.rect, size), size: size)),
            duration: 0.8) {
            glowSlug = slug
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                if glowSlug == slug { glowSlug = nil }
            }
        }
    }

    private func jump(to m: TimeGridMonth) {
        let y = TimeGridDates.isoWeek(m.newest).year
        if y != year { setYear(y) }
        if let idx = items.firstIndex(where: { $0.slug == m.slug }) {
            flyToItem(at: idx)
        } else {
            pendingSlug = m.slug
            libraryWindow?.loadAll()
        }
    }

    private func goResume(_ r: TimeGridResume) {
        if r.year != year { setYear(r.year) }
        filled = false
        fly(to: clamped(.centred(on: CGPoint(x: r.x, y: r.y), k: r.k, size: size)), duration: 0.8)
    }

    private func noteResume() {
        guard !filled, full == nil, motion == nil, size.width > 0 else { return }
        let ctr = cam.centre(size)
        if layout.hasStello, hypot(ctr.x, ctr.y) < layout.header.width { return }
        var best: TimeGridLayout.Group?
        var bd = CGFloat.infinity
        for g in layout.groups where g.kind == .week {
            let d = max(0, g.x - ctr.x, ctr.x - g.x - g.width) + max(0, g.top - ctr.y, ctr.y - g.bottom)
            if d < bd { bd = d; best = g }
        }
        guard let best, bd <= 2000 else { return }
        TimeGridResume(year: year, x: ctr.x, y: ctr.y, k: cam.k,
                       title: best.short + (year != homeYear ? " \(year)" : "")).save()
    }

    /// The launch loads only the newest weeks (LibraryWindow): load more once the
    /// screen reaches weeks older than what's loaded, 1,500 saves at a time.
    private func growWindowIfNeeded() {
        guard let libraryWindow, libraryWindow.limit != nil, let oldest = items.last?.addedAt, size.width > 0 else { return }
        let view = cam.toWorld(CGRect(origin: .zero, size: size).insetBy(dx: -size.width, dy: -size.height))
        let reached = layout.groups.contains { g in
            g.kind == .week && g.start < oldest
                && g.x < view.maxX && g.x + g.width > view.minX && g.top < view.maxY && g.bottom > view.minY
        }
        if reached || year != homeYear { libraryWindow.gridReached(index: items.count, loaded: items.count) }
    }

    // MARK: - Label

    private func updateLabel(force: Bool = false) {
        guard !filled, full == nil, size.width > 0, !layout.cards.isEmpty || layout.hasStello else {
            if filled { lastLabelAt = .now }
            return
        }
        lastLabelAt = .now
        let c = currentCam(at: .now)
        let view = c.toWorld(CGRect(origin: .zero, size: size))
        var n = 0
        for i in layout.cards(in: view) {
            let idx = layout.cards[i].index
            if let m = matches, idx < items.count, !m.contains(items[idx].slug) { continue }
            n += 1
        }
        let mid = c.toWorld(CGRect(x: size.width * 0.2, y: size.height * 0.2, width: size.width * 0.6, height: size.height * 0.6))
        var fast = false
        if let m = motion, case let .glide(_, v) = m.kind {
            let t = Date.now.timeIntervalSince(m.start)
            fast = hypot(v.dx, v.dy) * exp(-TimeGridMotion.friction * t) > 1400
        }
        let words = layout.phrase(screen: size, world: mid, toScreen: { c.toScreen($0) }, coarse: fast, now: .now)
        let narrowed = matches != nil
        var main: String, week: String
        if n > 0 {
            main = narrowed ? "\(n) match\(n == 1 ? "" : "es")" : "\(n) save\(n == 1 ? "" : "s")"
            week = words?.main ?? ""
        } else {
            main = narrowed ? "No matches here" : "Nothing saved here"
            week = ""
        }
        if year != homeYear, !week.isEmpty, week.range(of: #"\d{4}"#, options: .regularExpression) == nil { week += " \(year)" }
        if main != labelMain || week != labelWeek {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                labelMain = main
                labelWeek = week
            }
        }
    }

    #if DEBUG
    /// `-scaleCheck -screenshotCleanStore -screenshotCalendar`: ScaleCheck visits every
    /// week, alternating card zoom and the painted far zoom.
    private func installScaleCheck() {
        guard ScaleCheck.isEnabled else { return }
        ScaleCheck.weekKeys = { layout.groups.filter { $0.kind == .week }.map(\.text) }
        ScaleCheck.scrollToWeek = { key in
            guard let g = layout.groups.first(where: { $0.kind == .week && $0.text == key }) else { return }
            interrupt()
            filled = false
            let far = (layout.groups.firstIndex { $0.text == key } ?? 0) % 2 == 1
            cam = clamped(.centred(on: CGPoint(x: g.x + g.width / 2, y: (g.top + g.bottom) / 2),
                                   k: far ? max(minK(size), 0.08) : 0.6, size: size))
            settled()
        }
    }
    #endif

    // MARK: - Months + taglines

    private func refreshMonths() async {
        let container = context.container
        let list = await Task.detached(priority: .utility) { Self.monthIndex(container: container) }.value
        months = list
    }

    /// Every save's date, read on a background context so the jump menu covers the
    /// whole library while the launch window holds only the newest weeks.
    nonisolated private static func monthIndex(container: ModelContainer) -> [TimeGridMonth] {
        let ctx = ModelContext(container)
        var d = FetchDescriptor<Item>()
        d.propertiesToFetch = [\.slug, \.addedAt]
        let all = (try? ctx.fetch(d)) ?? []
        return TimeGridMonth.index(all.map { ($0.slug, $0.addedAt) })
    }

    private func rotateTaglines() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(4))
            guard layout.hasStello, size.width > 0 else { continue }
            let r = cam.toScreen(layout.headerRect)
            // Only when the tagline shows, so an idle app doesn't redraw for nothing.
            if 3 * cam.k >= 9, r.maxX > 0, r.minX < size.width, r.maxY > 0, r.minY < size.height {
                tagIndex = (tagIndex + 1) % Self.taglines.count
            }
        }
    }
}

// MARK: - Cards layer

struct TimeGridPlaced {
    let item: Item
    let rect: CGRect
    let miss: Bool
    let glow: Bool
}

/// The cards near the screen, laid out at about screen size (TimeGridView.layoutZoom);
/// the camera scales the small leftover and moves the layer.
/// Equatable on a token so a pan that shows the same cards skips this body.
struct TimeGridCards: View, Equatable {
    struct Token: Equatable {
        let ids: [Int]
        let bucket: CGFloat
        let k0: CGFloat
        let drawWidth: CGFloat
        let overlays: Bool
        let matchVersion: Int
        let glow: String?
        let year: Int
        let count: Int
    }

    let placed: [TimeGridPlaced]
    let token: Token
    let columnWidth: CGFloat
    let drawWidth: CGFloat
    let overlays: Bool
    let gridColumns: Int
    let onOpen: (Item) -> Void

    @Environment(\.appTheme) private var theme

    nonisolated static func == (a: TimeGridCards, b: TimeGridCards) -> Bool { a.token == b.token }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(placed, id: \.item.id) { p in
                ItemCardView(item: p.item, resolvedColumns: overlays ? gridColumns : 12, columnWidth: columnWidth,
                             coverDrawWidth: drawWidth, onOpen: { onOpen(p.item) })
                    .frame(width: p.rect.width, height: p.rect.height, alignment: .top)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .overlay {
                        if p.glow {
                            RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(theme.accentColor, lineWidth: 2)
                        }
                    }
                    .opacity(p.miss ? 0.12 : 1)
                    .offset(x: p.rect.minX, y: p.rect.minY)
            }
        }
    }
}

/// A press of the full view's bar buttons, passed down to the calendar.
struct TimeGridStep: Equatable {
    let id: Int
    /// -1 older, +1 newer, 0 back to the calendar.
    let delta: Int
}

/// The stage's clip: the frame's inside while the Stello card fills it.
struct TimeGridClip: Shape {
    var rect: CGRect
    var radius: CGFloat
    func path(in _: CGRect) -> Path { Path(roundedRect: rect, cornerRadius: radius) }
}

// MARK: - Far-zoom pictures

/// Small cover bitmaps for the painted far zoom (web `keepBitmap`): 64 px, at most
/// 700 kept. The cover bytes are read and decoded on a background context that is
/// thrown away after each batch, so the far zoom never keeps full-size covers in
/// memory or reads them on the main thread.
@MainActor @Observable
final class TimeGridThumbs {
    private(set) var version = 0
    @ObservationIgnored private var images: [UUID: CGImage] = [:]
    @ObservationIgnored private var order: [UUID] = []
    @ObservationIgnored private var failed: Set<UUID> = []
    @ObservationIgnored private var pending: [UUID] = []
    @ObservationIgnored private var inFlight: Set<UUID> = []
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var bumpPending = false
    /// 64 px covers a painted column up to 32pt at 2x; far zoom never needs more.
    static let cap = 700
    static let pixels = 64
    static let batch = 48

    func image(_ id: UUID) -> CGImage? { images[id] }
    func needs(_ id: UUID) -> Bool {
        images[id] == nil && !failed.contains(id) && !inFlight.contains(id)
    }

    /// What's on screen now replaces whatever was still waiting.
    func load(_ ids: [UUID], container: ModelContainer) {
        pending = ids.filter { needs($0) }
        pump(container)
    }

    private func pump(_ container: ModelContainer) {
        guard !busy, !pending.isEmpty else { return }
        let ids = Array(pending.prefix(Self.batch))
        pending.removeFirst(ids.count)
        busy = true
        inFlight.formUnion(ids)
        Task { @MainActor in
            let got = await Task.detached(priority: .utility) { Self.decodeBatch(ids, container: container) }.value
            for (id, img) in got { keep(id, img) }
            for id in ids where images[id] == nil { failed.insert(id) }
            inFlight.subtract(ids)
            busy = false
            bump()
            pump(container)
        }
    }

    private func keep(_ id: UUID, _ img: CGImage) {
        images[id] = img
        order.append(id)
        if order.count > Self.cap {
            let drop = order.prefix(order.count - Self.cap)
            for d in drop { images[d] = nil }
            order.removeFirst(drop.count)
        }
    }

    /// One redraw per batch of arrivals, not one per picture.
    private func bump() {
        guard !bumpPending else { return }
        bumpPending = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            bumpPending = false
            version &+= 1
        }
    }

    nonisolated static func decodeBatch(_ ids: [UUID], container: ModelContainer) -> [(UUID, CGImage)] {
        let ctx = ModelContext(container)
        ctx.autosaveEnabled = false
        let d = FetchDescriptor<Item>(predicate: #Predicate { ids.contains($0.id) })
        let found = (try? ctx.fetch(d)) ?? []
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ]
        var out: [(UUID, CGImage)] = []
        for item in found {
            // Same pick as `Item.coverImage` (primary first), without its main-actor cache.
            let imgs = (item.images ?? []).sorted { $0.isPrimary && !$1.isPrimary }
            for image in imgs {
                let made: CGImage? = autoreleasepool {
                    guard let data = image.data, !data.isEmpty,
                          let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
                    return CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary).flatMap(CoverImageCache.ownPixels)
                }
                if let made { out.append((item.id, made)); break }
            }
        }
        return out
    }
}

/// Near zoom: reads each card's cover bytes on a throwaway background context,
/// decodes it at the card's size into the shared `CoverImageCache`, and records the
/// byte count, so `ItemCardView` finds its bitmap and never reads the file on the main
/// thread (the main context would keep every cover's bytes for the whole session).
@MainActor @Observable
final class TimeGridCovers {
    private(set) var version = 0
    /// What was prepared for an item: its cover cache base key ("<id>-<bytes>", nil =
    /// no cover to show), the card width it was decoded for, and the long side in pixels.
    private struct Entry { let key: String?; let width: CGFloat; let px: Int }
    @ObservationIgnored private var base: [UUID: Entry] = [:]
    @ObservationIgnored private var pending: [(UUID, Item)] = []
    @ObservationIgnored private var inFlight: Set<UUID> = []
    @ObservationIgnored private var busy = false
    @ObservationIgnored private var bumpPending = false
    static let batch = 24

    /// True when the card can draw at `width` without its view loading the cover file:
    /// a bitmap at least as big as the card needs is in memory (or there is no cover).
    func ready(_ id: UUID, width: CGFloat) -> Bool {
        guard let e = base[id] else { return false }
        guard let key = e.key else { return true }
        guard e.width >= width else { return false }
        return (CoverImageCache.largestPixels(forCover: key) ?? 0) >= e.px
    }

    func needs(_ id: UUID, width: CGFloat) -> Bool { !ready(id, width: width) && !inFlight.contains(id) }

    func load(_ want: [(UUID, Item)], columnWidth: CGFloat, scale: CGFloat, container: ModelContainer) {
        pending = want.filter { needs($0.0, width: columnWidth) }
        pump(columnWidth: columnWidth, scale: scale, container: container)
    }

    private func pump(columnWidth: CGFloat, scale: CGFloat, container: ModelContainer) {
        guard !busy, !pending.isEmpty else { return }
        let batch = Array(pending.prefix(Self.batch))
        pending.removeFirst(batch.count)
        let ids = batch.map(\.0)
        let items = Dictionary(batch, uniquingKeysWith: { a, _ in a })
        busy = true
        inFlight.formUnion(ids)
        Task { @MainActor in
            let got = await Self.prepare(ids, columnWidth: columnWidth, scale: scale, container: container)
            // Check each pick against the card's own pick on the main context, so the
            // card's key and size match and it never reads the cover file itself.
            // (Unordered relationships can list images in another order on another context.)
            var redo: [Redo] = []
            for g in got {
                for (pid, n) in g.bytes { ItemImage.noteRenderableBytes(n, for: pid) }
                for pid in g.unreadable { ItemImage.noteNotRenderable(pid) }
                guard let item = items[g.id] else { continue }
                guard let cover = item.coverImage, let n = cover.renderableByteCount else {
                    base[g.id] = Entry(key: nil, width: columnWidth, px: 0)
                    continue
                }
                let key = "\(g.id.uuidString)-\(n)"
                let px = CoverImageCache.exactPixels(width: columnWidth, scale: scale,
                                                     aspect: Self.aspect(cover.width, cover.height))
                if key == g.base, px <= g.px {
                    base[g.id] = Entry(key: key, width: columnWidth, px: g.px)
                } else {
                    redo.append(Redo(id: g.id, image: cover.persistentModelID, key: key, px: px))
                }
            }
            if !redo.isEmpty {
                let done = await Self.decode(redo, container: container)
                for r in redo where done.contains(r.id) {
                    base[r.id] = Entry(key: r.key, width: columnWidth, px: r.px)
                }
            }
            inFlight.subtract(ids)
            busy = false
            bump()
            pump(columnWidth: columnWidth, scale: scale, container: container)
        }
    }

    private func bump() {
        guard !bumpPending else { return }
        bumpPending = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            bumpPending = false
            version &+= 1
        }
    }

    nonisolated static func aspect(_ w: Int?, _ h: Int?) -> CGFloat {
        if let w, let h, w > 0, h > 0 { return CGFloat(w) / CGFloat(h) }
        return 1200.0 / 630.0
    }

    struct Prepared: Sendable {
        let id: UUID
        let base: String?
        let px: Int
        let bytes: [(PersistentIdentifier, Int)]
        let unreadable: [PersistentIdentifier]
    }

    struct Redo: Sendable {
        let id: UUID
        let image: PersistentIdentifier
        let key: String
        let px: Int
    }

    nonisolated static func prepare(_ ids: [UUID], columnWidth: CGFloat, scale: CGFloat,
                                    container: ModelContainer) async -> [Prepared] {
        await Task.detached(priority: .userInitiated) { () -> [Prepared] in
            let ctx = ModelContext(container)
            ctx.autosaveEnabled = false
            let d = FetchDescriptor<Item>(predicate: #Predicate { ids.contains($0.id) })
            let found = (try? ctx.fetch(d)) ?? []
            var out: [Prepared] = []
            for item in found {
                var bytes: [(PersistentIdentifier, Int)] = []
                var unreadable: [PersistentIdentifier] = []
                var pick: (data: Data, w: Int?, h: Int?)?
                var pickPrimary = false
                for image in item.images ?? [] {
                    autoreleasepool {
                        guard let data = image.data, !data.isEmpty else { return }
                        guard image.sourceURL != nil || CoverImageDecoder.canDecode(data) else {
                            unreadable.append(image.persistentModelID)
                            return
                        }
                        bytes.append((image.persistentModelID, data.count))
                        // Same pick as `Item.coverImage`: a primary with bytes, else any.
                        if pick == nil || (image.isPrimary && !pickPrimary) {
                            pick = (data, image.width, image.height)
                            pickPrimary = image.isPrimary
                        }
                    }
                }
                guard let pick else {
                    out.append(Prepared(id: item.id, base: nil, px: 0, bytes: bytes, unreadable: unreadable))
                    continue
                }
                let key = "\(item.id.uuidString)-\(pick.data.count)"
                let px = CoverImageCache.exactPixels(width: columnWidth, scale: scale,
                                                     aspect: Self.aspect(pick.w, pick.h))
                _ = await CoverImageCache.decode(pick.data, key: "\(key)-\(px)", maxPixels: px, cover: key)
                out.append(Prepared(id: item.id, base: key, px: px, bytes: bytes, unreadable: unreadable))
            }
            return out
        }.value
    }

    /// Decodes the exact image the card picked, read by id on a throwaway context.
    nonisolated static func decode(_ list: [Redo], container: ModelContainer) async -> Set<UUID> {
        await Task.detached(priority: .userInitiated) { () -> Set<UUID> in
            let ctx = ModelContext(container)
            ctx.autosaveEnabled = false
            var done: Set<UUID> = []
            for r in list {
                // Fetch rather than model(for:): that hands back a stub for a row this
                // context can't load (in-memory store, an image not saved yet), and
                // reading it trips a SwiftData assertion.
                let id = r.image
                var fd = FetchDescriptor<ItemImage>(predicate: #Predicate { $0.persistentModelID == id })
                fd.fetchLimit = 1
                guard let image = (try? ctx.fetch(fd))?.first,
                      let data = image.data, !data.isEmpty else { continue }
                if await CoverImageCache.decode(data, key: "\(r.key)-\(r.px)", maxPixels: r.px, cover: r.key) != nil {
                    done.insert(r.id)
                }
            }
            return done
        }.value
    }
}

// MARK: - Resume

/// Where you last looked (web `stello.calendar.resume`), in world space.
struct TimeGridResume: Codable {
    let year: Int
    let x: CGFloat
    let y: CGFloat
    let k: CGFloat
    let title: String

    static let key = "stello.calendar.resume"

    static func load() -> TimeGridResume? {
        guard let d = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(TimeGridResume.self, from: d)
    }

    func save() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.key) }
    }
}
