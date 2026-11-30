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
    /// Constellation: the canvas on this same stage (the view switch's second side).
    var constellation = false
    /// iPhone full view: the details sit under the picture in their own rounded box.
    var inlineDetails = false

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
    /// The picture the full view shows when it isn't the cover (picked in the strip).
    @State private var fullImageID: PersistentIdentifier?
    // Constellation (TimeGridConstellation.swift): the calendar's layout kept while the
    // canvas shows, the save being dragged, the one under the pointer, the drop-to-group box.
    @State private var calLayout = TimeGridLayout()
    @State private var slugIndex: [String: Int] = [:]
    @State private var conDrag: (i: Int, origin: CGPoint)?
    @State private var hoverCard: Int?
    /// The empty day whose dot is under the pointer (its date shows above it).
    @State private var hoverEmpty: Int?
    @State private var conSuggest: ConSuggest?
    @State private var conFeatures = ConFeatures()
    @State private var savePrompt = false
    @State private var saveName = ""
    @State private var renameGroup: String?
    @State private var renameText = ""
    @State private var groupDrag: (id: String, from: [String: CGPoint])?
    @State private var newestSeen: UUID?
    /// "Not related" on a group's + Maybe, by group id.
    @State private var conNo: [String: Set<String>] = [:]
    #if DEBUG
    @State private var conShotToken = 0
    #endif
    #if DEBUG
    @State private var shotFull = UserDefaults.standard.integer(forKey: "screenshotCalendarFull") > 0
    #endif
    @FocusState private var focused: Bool

    private var homeYear: Int { TimeGridDates.homeWeek().year }

    // MARK: - Frame

    private func frameRect(_ s: CGSize) -> CGRect {
        let t = max(frameTop, topInset + 8)
        // Full view: the thumbnail strip sits between the picture and the bar.
        let strip: CGFloat = full != nil ? Self.stripHeight + 8 : 0
        var h = max(0, s.height - bottomReserve - t - strip)
        if full != nil && inlineDetails { h = max(160, (h * 0.42).rounded()) }   // the details take the rest
        return CGRect(x: inset, y: t, width: max(0, s.width - 2 * inset), height: h)
    }
    static let stripHeight: CGFloat = 56

    /// The full view's picture: the cover, or the one picked in the strip (its own shape).
    private var fullShownImage: ItemImage? {
        guard let id = fullImageID, let item = fullItem else { return nil }
        return (item.images ?? []).first { $0.persistentModelID == id }
    }
    private func fullRect(_ i: Int) -> CGRect {
        let r = layout.cards[i].rect
        guard i == full, let img = fullShownImage, let w = img.width, let h = img.height, w > 0, h > 0 else { return r }
        return CGRect(x: r.minX, y: r.minY, width: r.width, height: (r.width * CGFloat(h) / CGFloat(w)).rounded())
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
        let f = frameRect(size), r = fullRect(i), s = f.width / max(1, r.width)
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
        let r = fullRect(i), h = r.height * f.width / max(1, r.width)
        return CGRect(x: f.minX, y: f.minY + fullPad(f, r), width: f.width, height: min(f.height, h.rounded()))
    }

    /// A long image scrolls: the camera moves only up and down, between its top and bottom.
    private func clampedFull(_ c: TimeGridCamera) -> TimeGridCamera {
        guard let i = full, i < layout.cards.count else { return c }
        let t = fullCamera(i), r = fullRect(i), clip = fullClip(frameRect(size))
        let yBottom = clip.maxY - r.maxY * t.k
        return TimeGridCamera(x: t.x, y: min(t.y, max(min(yBottom, t.y), c.y)), k: t.k)
    }

    private var fullScrolls: Bool {
        guard let i = full, i < layout.cards.count else { return false }
        let f = frameRect(size), r = fullRect(i)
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
        if full != i { fullImageID = nil }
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
        if layout.isConstellation {   // Near it on this canvas
            let c = layout.cards[i].rect
            let others = layout.cards.indices.filter { $0 != i && !layout.ghosts.contains($0) }
                .sorted { hypot(layout.cards[$0].rect.minX - c.minX, layout.cards[$0].rect.minY - c.minY) < hypot(layout.cards[$1].rect.minX - c.minX, layout.cards[$1].rect.minY - c.minY) }
            return [i] + others.prefix(10)
        }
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
            let r = c.toScreen(fullRect(i))
            ItemCardView(item: item, resolvedColumns: gridColumns, columnWidth: r.width, coverDrawWidth: r.width,
                         fullView: true, shownImage: fullShownImage, onOpen: nil)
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
                Section(layout.isConstellation ? "Near it on this canvas" : "Saved the same day") {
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

    // Constellation's and the full view's hooks wrap the body (conChrome): a function on
    // this view, so their @State reads stay live (a separate ViewModifier would read defaults).
    var body: some View { conChrome(baseBody) }

    private var baseBody: some View {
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
        .onChange(of: matches) { _, _ in matchVersion &+= 1; if constellation { layout = conLayout() }; updateLabel(force: true) }
        .onChange(of: fullStep) { _, st in
            guard let st else { return }
            if st.delta == 0 { closeFull() } else { stepFull(st.delta) }
        }
        .task(id: items.count) { await refreshMonths() }
        #if DEBUG
        .onAppear { installScaleCheck() }
        #endif
        .task { await rotateTaglines() }
        #if DEBUG
        .task { await conScreenshotState() }
        .onChange(of: conShotToken) { _, _ in conShot() }
        #endif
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
            if layout.isConstellation && full == nil {
                Canvas { ctx, _ in drawCon(ctx, c, s) }.allowsHitTesting(false)
                conGroupPills(c, f)
            }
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
        // iPhone: the details under the strip, in their own rounded box
        .overlay(alignment: .topLeading) {
            if full != nil, inlineDetails, let item = fullItem {
                let top = f.maxY + 8 + Self.stripHeight + 8
                ScrollView { CardSubcards(item: item).padding(12) }
                    .frame(width: f.width, height: max(0, s.height - bottomReserve - top - 4))
                    .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(theme.surfaceRaised))
                    .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(theme.border, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                    .offset(x: f.minX, y: top)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        // the save's pictures, under the picture and outside its clip: a tap shows one; Set as cover and Add beside them
        .overlay(alignment: .topLeading) {
            if full != nil, let item = fullItem {
                DetailImageStrip(item: item, stripOnly: true, selection: $fullImageID)
                    .frame(width: f.width, height: Self.stripHeight)
                    .offset(x: f.minX, y: f.maxY + 8)
            }
        }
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
        .onContinuousHover { phase in
            if !layout.isConstellation {   // an empty day's dot shows its date
                var hit: Int?
                if case .active(let p) = phase, full == nil, !filled {
                    let w = cam.toWorld(p), pad = 10 / cam.k
                    hit = layout.empties(in: CGRect(x: w.x - pad, y: w.y - pad, width: 2 * pad, height: 2 * pad)).first { i in
                        let e = layout.empties[i]; return hypot((e.rect.midX - w.x) * cam.k, (e.rect.midY - w.y) * cam.k) <= 10
                    }
                }
                if hit != hoverEmpty { hoverEmpty = hit }
            }
            guard layout.isConstellation, conDrag == nil else { if hoverCard != nil { hoverCard = nil }; return }
            if case .active(let p) = phase { let i = layout.card(at: cam.toWorld(p)); if i != hoverCard { hoverCard = i } } else if hoverCard != nil { hoverCard = nil }
        }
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
        var spots = 0
        for i in vis {
            let card = layout.cards[i]
            guard card.index < items.count else { continue }
            let item = items[card.index]
            // A card shows once its cover is decoded off the main thread; until then
            // the world layer draws its colour block.
            guard let id = itemID(card.index), covers.ready(id, width: drawWidth) else { continue }
            shown.append(i)
            let r = card.rect
            if layout.isConstellation { spots = spots &* 31 &+ Int(r.minX) &* 7 &+ Int(r.minY) &+ (layout.ghosts.contains(i) ? 1 : 0) }
            placed.append(TimeGridPlaced(item: item, rect: CGRect(x: r.minX * k0, y: r.minY * k0, width: r.width * k0, height: r.height * k0),
                                         miss: matches.map { !$0.contains(item.slug) } ?? false,
                                         glow: glowSlug == item.slug, ghost: layout.ghosts.contains(i)))
        }
        return TimeGridCards(
            placed: placed,
            token: TimeGridCards.Token(ids: shown, bucket: bucket, k0: k0, drawWidth: drawWidth, overlays: overlays,
                                       matchVersion: matchVersion,
                                       glow: glowSlug, year: year, count: items.count, spots: spots),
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
        // A day with no saves: one dot, the outline dots' size at any zoom (Arjun, Nov 30).
        do {
            let view = c.toWorld(CGRect(origin: .zero, size: s))
            for i in layout.empties(in: view) {
                let e = layout.empties[i], p = c.toScreen(CGPoint(x: e.rect.midX, y: e.rect.midY))
                let r: CGFloat = hoverEmpty == i ? 4 * 1.35 : 4
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                         with: .color(theme.textDim.opacity(e.future ? 0.45 : 1)))
            }
        }
        if let h = hoverEmpty, h < layout.empties.count {
            let e = layout.empties[h], p = c.toScreen(CGPoint(x: e.rect.midX, y: e.rect.midY))
            let d = e.day
            let label = "\(TimeGridDates.days[TimeGridDates.weekday(d)]) \(TimeGridDates.day(d)) \(TimeGridDates.months[TimeGridDates.month(d)])"
            let t = ctx.resolve(Text(label).font(.karst(size: 11)).foregroundStyle(.white))
            let sz = t.measure(in: CGSize(width: 300, height: 30))
            let box = CGRect(x: p.x - sz.width / 2 - 8, y: p.y - 10 - 20, width: sz.width + 16, height: 20)
            ctx.fill(Path(roundedRect: box, cornerRadius: 10), with: .color(.black))
            ctx.draw(t, at: CGPoint(x: box.midX, y: box.midY), anchor: .center)
        }
        if !painting {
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
            var p = c.toScreen(CGPoint(x: g.x, y: g.top))
            var w = g.width * c.k
            var y0 = p.y, y1 = c.toScreen(CGPoint(x: g.x, y: g.bottom)).y
            // Zoomed out, a week or month's columns sit in one rounded box (same line colour) that clears them.
            // the day's label line sits 8 above its first save
            if g.kind == .day { y0 -= 8; y1 = y0 } else { let px = max(1, min(8, TimeGridLayout.weekGap * c.k / 2 - 1)); y0 -= mode == .day ? 26 : 10; y1 += 10; p.x -= px; w += 2 * px }   // clear of its saves, never over its neighbour
            guard p.x < s.width, p.x + w > 0, y0 - 20 < s.height, y1 > 0 else { continue }
            if g.kind == .day { ctx.fill(Path(CGRect(x: p.x, y: y0, width: w, height: 1)), with: .color(line)) }
            else {
                // a week or month shows its label and box only while at least half of it is inside the frame (each way)
                let fx = (min(p.x + w, f.maxX) - max(p.x, f.minX)) / max(1, w)
                let fy = (min(y1, f.maxY) - max(y0, f.minY)) / max(1, y1 - y0)
                guard fx >= 0.5, fy >= 0.5 else { continue }
                ctx.stroke(Path(roundedRect: CGRect(x: p.x + 0.5, y: y0 + 0.5, width: w - 1, height: y1 - y0 - 1), cornerRadius: 6), with: .color(line), lineWidth: 1)
            }
            guard w >= 44 else { continue }
            let size: CGFloat = g.kind == .day ? 11 : g.kind == .week ? 12 : 13
            let color = g.kind == .day ? theme.textDim.opacity(0.5) : theme.textPrimary.opacity(0.5)
            let text = ctx.resolve(Text(g.text).font(.karst(size: size)).foregroundStyle(color))
            let topIn = y0 - 18 >= f.minY && y0 <= f.maxY
            let botIn = y1 >= f.minY && y1 + 18 <= f.maxY
            let at: CGPoint?
            let anchor: UnitPoint
            let lx = g.kind == .day ? p.x : p.x + 12
            if g.kind == .day || topIn { at = CGPoint(x: lx, y: y0 - 5); anchor = .bottomLeading }
            else if botIn { at = CGPoint(x: lx, y: y1 + 5); anchor = .topLeading }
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
            if layout.isConstellation { conMenu() } else {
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
        for (side, probe) in probes where !layout.isConstellation {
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
        if (year == homeYear || layout.isConstellation) && layout.hasStello {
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
                if conDrag != nil || (panStart == nil && conBeginDrag(at: v.startLocation)) { conDragMove(v.translation); return }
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
                if conDrag != nil { conDrop(); return }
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
        calLayout = layout
        colors = tints
        ids = items.map(\.id)
        var bySlug: [String: Int] = [:]
        for (i, item) in items.enumerated() { bySlug[item.slug] = i }
        slugIndex = bySlug
        if constellation { conNoteNewSave(); layout = conLayout() }
        if !placed {
            placed = true
            if constellation {
                interrupt(); filled = false; cam = conFitCamera()
            }
            else if layout.hasStello { fill(animated: false) } else { filled = false; cam = .centred(on: .zero, k: minK(size), size: size) }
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
        if layout.isConstellation, let con = CanvasStore.shared.con {   // the pill names the canvas
            let n = con.pos.count
            let sub = "\(n) save\(n == 1 ? "" : "s")" + (con.edited && con.id == nil ? " · not saved" : "")
            if con.name != labelMain || sub != labelWeek {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { labelMain = con.name; labelWeek = sub }
            }
            return
        }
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
    var ghost = false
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
        /// Where the shown cards sit: Constellation moves cards without changing which ones show.
        var spots = 0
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
                    .overlay {
                        if p.ghost {
                            RoundedRectangle(cornerRadius: 6, style: .continuous).inset(by: -3)
                                .stroke(theme.textDim, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        }
                    }
                    .opacity(p.miss ? 0.12 : p.ghost ? 0.5 : 1)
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

// MARK: - Constellation (the canvas on the calendar's stage)

/// Where a dragged save would group if you let go now (web `suggestOf`).
struct ConSuggest: Equatable {
    var slugs: [String]
    var name: String
    var join: String?
    var with: String
}

extension TimeGridView {
    /// Constellation's and the full view's hooks on the body (split out so the body type-checks quickly).
    fileprivate func conChrome<V: View>(_ v: V) -> some View {
        v
            .onChange(of: constellation) { _, on in switchView(on) }
            .onChange(of: fullImageID) { _, _ in if let i = full { interrupt(); cam = fullCamera(i) } }
        .onChange(of: inlineDetails) { _, _ in if let i = full { withAnimation(.smooth(duration: 0.3)) { interrupt(); cam = fullCamera(i) } } }
            .onChange(of: CanvasStore.shared.con) { _, _ in if constellation, conDrag == nil, groupDrag == nil { layout = conLayout(); updateLabel(force: true) } }
            .overlay(alignment: .top) {
            if let notice = CanvasStore.shared.notice {
                Text(notice)
                    .font(.karst(size: 13)).foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(height: 28)
                    .background(Capsule().fill(.black))
                    .padding(.top, max(frameTop, topInset + 8) + 28)
                    .transition(.opacity)
                    .task(id: notice) { try? await Task.sleep(for: .seconds(2.4)); if CanvasStore.shared.notice == notice { CanvasStore.shared.notice = nil } }
            }
        }
            .onChange(of: CanvasStore.shared.currentID) { _, _ in if constellation { conReload(animated: true) } }
            .onChange(of: CanvasStore.shared.doc.cards.count) { _, _ in if constellation, conDrag == nil { conReload(animated: false) } }
            .alert("Name this canvas", isPresented: $savePrompt) {
            TextField("Canvas name", text: $saveName)
            Button("Save") { let n = saveName; Task { await CanvasStore.shared.conSaveAs(n); updateLabel(force: true) } }
            Button("Cancel", role: .cancel) {}
        }
            .alert("Rename group", isPresented: Binding(get: { renameGroup != nil }, set: { if !$0 { renameGroup = nil } })) {
            TextField("Group name", text: $renameText)
            Button("Rename") { if let id = renameGroup { conRenameGroup(id, renameText) }; renameGroup = nil }
            Button("Cancel", role: .cancel) { renameGroup = nil }
        }
    }

    static func cardHeight(_ item: Item) -> CGFloat {
        let aspect = item.coverAspect
        return aspect > 0 ? (col / CGFloat(aspect)).rounded() : 140
    }

    private var store: CanvasStore { .shared }

    private func heightOf(_ slug: String) -> CGFloat? {
        guard let i = slugIndex[slug], i < items.count else { return nil }
        return Self.cardHeight(items[i])
    }

    /// This week (or the last 7 days when the week has just begun), newest first, loosely round Stello.
    private func conFresh() -> ConstellationCanvas {
        let (ty, tw) = TimeGridDates.isoWeek(.now)
        var list = items.filter { let w = TimeGridDates.isoWeek($0.addedAt); return w.year == ty && w.week == tw }
        if list.count < 6 { let since = Date.now.addingTimeInterval(-7 * 86_400); list = items.filter { $0.addedAt >= since } }
        list = Array(list.sorted { $0.addedAt > $1.addedAt }.prefix(60))
        let hb = calLayout.headerRect.insetBy(dx: -40, dy: -40)
        let f = frameRect(size)
        let pos = TimeGridCon.loosePlace(list.map { ($0.slug, Self.cardHeight($0)) }, avoid: [hb], seed: 45, aspect: f.width / max(1, f.height))
        return ConstellationCanvas(id: nil, name: "This week", pos: pos, groups: [], edited: false)
    }

    private func conEnsure() {
        if store.con == nil || (store.con?.id != nil && store.con?.id != store.currentID) {
            store.con = store.conFromDoc(header: calLayout.headerRect, height: heightOf) ?? conFresh()
        }
    }

    func conLayout() -> TimeGridLayout {
        conEnsure()
        guard let con = store.con else { return calLayout }
        var placed: [(index: Int, rect: CGRect, date: Date, ghost: Bool)] = []
        var occupied: [CGRect] = [calLayout.headerRect.insetBy(dx: -40, dy: -40)]
        for (slug, p) in con.pos {
            guard let i = slugIndex[slug], i < items.count else { continue }
            let r = CGRect(x: p.x, y: p.y, width: Self.col, height: Self.cardHeight(items[i]))
            placed.append((i, r, items[i].addedAt, false)); occupied.append(r)
        }
        // Searching: matches that aren't on the canvas show faintly around it; drag one in to keep it.
        if let m = matches {
            var list: [Item] = []
            for item in items where m.contains(item.slug) && con.pos[item.slug] == nil { list.append(item); if list.count >= 24 { break } }
            let box = occupied.reduce(CGRect.null) { $0.union($1) }
            let f = frameRect(size)
            let spots = TimeGridCon.loosePlace(list.map { ($0.slug, Self.cardHeight($0)) }, avoid: occupied, seed: 7,
                                               r0: max(abs(box.minY), abs(box.maxY)) + 160, aspect: f.width / max(1, f.height))
            for item in list {
                guard let p = spots[item.slug], let i = slugIndex[item.slug] else { continue }
                placed.append((i, CGRect(x: p.x, y: p.y, width: Self.col, height: Self.cardHeight(item)), item.addedAt, true))
            }
        }
        return TimeGridLayout(constellation: placed, header: calLayout.header)
    }

    func conFitCamera() -> TimeGridCamera {
        let b = layout.members.isEmpty ? calLayout.headerRect : layout.members
        let f = frameRect(size)
        let k = max(minK(size), min(maxK(size), f.width * 0.8 / max(1, b.width), f.height * 0.85 / max(1, b.height)))
        return .centred(on: CGPoint(x: b.midX, y: b.midY), k: k, size: size)
    }

    /// Calendar ↔ Constellation: each save glides to its spot in the other view, the camera with it.
    func switchView(_ on: Bool) {
        // Not laid out yet (the switch came before the first layout): relayout places it.
        guard size.width > 0, placed else { return }
        leaveFull()
        filled = false
        hoverCard = nil
        let next = on ? conLayout() : calLayout
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.7)) { layout = next }
        if on {
            newestSeen = items.first?.id
            fly(to: conFitCamera(), duration: 0.7)
        } else {
            let k = min(cam.k, outK(calLayout.headerRect, size))
            fly(to: clamped(.centred(on: .zero, k: max(minK(size), k), size: size)), duration: 0.7)
        }
        labelMain = ""
        updateLabel(force: true)
    }

    /// The open canvas changed (switched, or changed elsewhere): show it as it is now.
    func conReload(animated: Bool) {
        if let c = store.con, c.id == nil, store.doc.cards.isEmpty { return }   // still the unsaved "This week"
        store.con = store.conFromDoc(header: calLayout.headerRect, height: heightOf) ?? conFresh()
        let next = conLayout()
        if animated { withAnimation(.smooth(duration: 0.6)) { layout = next }; fly(to: conFitCamera(), duration: 0.6) } else { layout = next }
        updateLabel(force: true)
    }

    /// A new save while Constellation shows lands in the middle of the view.
    func conNoteNewSave() {
        guard let first = items.first else { return }
        defer { newestSeen = first.id }
        guard let seen = newestSeen, seen != first.id, Date.now.timeIntervalSince(first.addedAt) < 120,
              var con = store.con, con.pos[first.slug] == nil else { return }
        let w = cam.toWorld(CGPoint(x: size.width / 2, y: size.height / 2))
        con.pos[first.slug] = CGPoint(x: (w.x - Self.col / 2).rounded(), y: (w.y - Self.cardHeight(first) / 2).rounded())
        con.edited = true
        store.con = con
        store.conPersist([first.slug])
    }

    @ViewBuilder func conMenu() -> some View {
        let con = store.con
        if con?.id == nil {
            Button(con?.edited == true ? "Save…" : "Change something, then save") { saveName = ""; savePrompt = true }
                .disabled(con?.edited != true)
        } else {
            Text("Saved as you go")
        }
        Section("Your canvases") {
            ForEach(store.canvases) { c in
                Button { Task { await store.switchTo(c.id) } } label: {
                    if c.id == con?.id { Label(c.name, systemImage: "checkmark") } else { Text(c.name) }
                }
            }
        }
        Section("Start") {
            Button { conStartFresh() } label: { Text("This week, laid out loosely") }
        }
        if let id = con?.id, id != CanvasStore.libraryID {
            Button("Delete “\(con?.name ?? "")”", role: .destructive) { Task { await store.deleteCurrent(); conReload(animated: true) } }
        }
    }

    private func conStartFresh() {
        store.con = conFresh()
        let next = conLayout()
        withAnimation(.smooth(duration: 0.6)) { layout = next }
        fly(to: conFitCamera(), duration: 0.6)
        updateLabel(force: true)
    }

    // MARK: Drag a save: lines to what it shares, a dotted box when it would group

    func conBeginDrag(at p: CGPoint) -> Bool {
        guard layout.isConstellation, full == nil, let i = layout.card(at: cam.toWorld(p)) else { return false }
        interrupt(); focused = true
        conDrag = (i, layout.cards[i].rect.origin)
        hoverCard = nil
        return true
    }

    func conDragMove(_ t: CGSize) {
        guard let d = conDrag else { return }
        let o = CGPoint(x: (d.origin.x + t.width / cam.k).rounded(), y: (d.origin.y + t.height / cam.k).rounded())
        layout.move(card: d.i, to: o)
        conSuggest = suggest(for: d.i)
    }

    func conDrop() {
        guard let d = conDrag, var con = store.con, d.i < layout.cards.count else { conDrag = nil; return }
        conDrag = nil
        let card = layout.cards[d.i], slug = items[card.index].slug
        con.pos[slug] = card.rect.origin
        con.edited = true
        // Dropped next to a save: they group. Dropped clear of its group: it leaves it.
        let cur = con.groups.firstIndex { $0.slugs.contains(slug) }
        if let sg = conSuggest {
            if let cur, con.groups[cur].id != sg.join { con.groups[cur].slugs.removeAll { $0 == slug } }
            if let j = sg.join, let gi = con.groups.firstIndex(where: { $0.id == j }) {
                if !con.groups[gi].slugs.contains(slug) { con.groups[gi].slugs.append(slug) }
            } else {
                for gi in con.groups.indices { con.groups[gi].slugs.removeAll { $0 == sg.with } }
                con.groups.append(.init(id: CanvasDoc.newID(), name: sg.name, slugs: [sg.with, slug]))
            }
        } else if let cur {
            let rest = con.groups[cur].slugs.filter { $0 != slug }
            let box = rest.compactMap { s in layout.cardOfItem[slugIndex[s] ?? -1].map { layout.cards[$0].rect } }.reduce(CGRect.null) { $0.union($1) }
            if box.isNull || !box.insetBy(dx: -60, dy: -60).contains(CGPoint(x: card.rect.midX, y: card.rect.midY)) { con.groups[cur].slugs = rest }
        }
        con.groups.removeAll { $0.slugs.count < 2 }
        conSuggest = nil
        store.con = con
        store.conPersist([slug])
        layout = conLayout()
        updateLabel(force: true)
    }

    private func suggest(for i: Int) -> ConSuggest? {
        let c = layout.cards[i].rect, slug = items[layout.cards[i].index].slug
        var best: (j: Int, g: CGFloat)?
        for j in layout.cards.indices where j != i && !layout.ghosts.contains(j) {
            let m = layout.cards[j].rect
            let gx = max(0, m.minX - c.maxX, c.minX - m.maxX), gy = max(0, m.minY - c.maxY, c.minY - m.maxY), g = hypot(gx, gy)
            if g <= TimeGridCon.snap, best == nil || g < best!.g { best = (j, g) }
        }
        guard let b = best, let con = store.con else { return nil }
        let other = items[layout.cards[b.j].index]
        let mine = con.groups.first { $0.slugs.contains(slug) }, theirs = con.groups.first { $0.slugs.contains(other.slug) }
        if let theirs, theirs.id == mine?.id { return nil }
        let slugs = theirs.map { $0.slugs.filter { $0 != slug } + [slug] } ?? [other.slug, slug]
        var name = theirs?.name
        if name == nil { conFeatures.prepare(items); name = conFeatures.rel(items[layout.cards[i].index], other).best.map { TimeGridCon.nice($0.tag) } ?? "New group" }
        return ConSuggest(slugs: slugs, name: name ?? "New group", join: theirs?.id, with: other.slug)
    }

    private func groupBox(_ slugs: [String]) -> CGRect? {
        let r = slugs.compactMap { s -> CGRect? in
            guard let i = slugIndex[s], let ci = layout.cardOfItem[i] else { return nil }
            return layout.cards[ci].rect
        }.reduce(CGRect.null) { $0.union($1) }
        return r.isNull ? nil : r
    }

    // MARK: Drawing: group tints, the drop box, lines (screen space, thin at any zoom)

    func drawCon(_ ctx: GraphicsContext, _ c: TimeGridCamera, _ s: CGSize) {
        guard let con = store.con else { return }
        let accent = theme.accentColor
        for g in con.groups {
            guard let b = groupBox(g.slugs) else { continue }
            let r = c.toScreen(b.insetBy(dx: -16, dy: -16))
            ctx.fill(Path(roundedRect: r, cornerRadius: 14), with: .color(accent.opacity(0.07)))
        }
        if let sg = conSuggest, let b = groupBox(sg.slugs) {
            let r = c.toScreen(b.insetBy(dx: -16, dy: -16)), p = Path(roundedRect: r, cornerRadius: 14)
            ctx.fill(p, with: .color(accent.opacity(0.06)))
            ctx.stroke(p, with: .color(accent), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
            tag(ctx, at: CGPoint(x: r.midX, y: r.minY - 14), (sg.join != nil ? "Drop to add to " : "Drop to group · ") + sg.name, bg: accent, fg: theme.accentContrast)
        }
        // lines: while dragging, to nearby saves that share something; otherwise for the save under the pointer
        conFeatures.prepare(items)
        var lines: [(a: Int, b: Int, kind: ConKind, tag: String, alpha: Double, label: Bool)] = []
        if let d = conDrag {
            let a = layout.cards[d.i]
            var near: [(Int, CGFloat, ConFeature)] = []
            for j in layout.cards.indices where j != d.i && !layout.ghosts.contains(j) {
                let b = layout.cards[j], dist = hypot(b.rect.midX - a.rect.midX, b.rect.midY - a.rect.midY)
                guard dist <= TimeGridCon.near else { continue }
                let r = conFeatures.rel(items[a.index], items[b.index])
                if r.score >= 1.8, let best = r.best { near.append((j, dist, best)) }
            }
            for (j, dist, f) in near.sorted(by: { $0.1 < $1.1 }).prefix(8) {
                lines.append((d.i, j, f.kind, f.tag, max(0.3, 1 - Double(dist / TimeGridCon.near)), dist < TimeGridCon.near * 0.65))
            }
        } else if let h = hoverCard, h < layout.cards.count, !layout.ghosts.contains(h) {
            let a = items[layout.cards[h].index]
            var all: [(Int, Double, ConFeature)] = []
            for j in layout.cards.indices where j != h && !layout.ghosts.contains(j) {
                let r = conFeatures.rel(a, items[layout.cards[j].index])
                if r.score >= 1.8, let best = r.best { all.append((j, r.score, best)) }
            }
            for (j, _, f) in all.sorted(by: { $0.1 > $1.1 }).prefix(6) { lines.append((h, j, f.kind, f.tag, 0.95, true)) }
        }
        for l in lines {
            let ra = c.toScreen(layout.cards[l.a].rect), rb = c.toScreen(layout.cards[l.b].rect)
            let pa = edge(ra, toward: CGPoint(x: rb.midX, y: rb.midY)), pb = edge(rb, toward: CGPoint(x: ra.midX, y: ra.midY))
            let col = (l.kind.color ?? theme.textPrimary).opacity(l.alpha)
            var p = Path(); p.move(to: pa); p.addLine(to: pb)
            ctx.stroke(p, with: .color(col), style: StrokeStyle(lineWidth: 1.6, dash: l.kind.dashed ? [6, 5] : []))
            for q in [pa, pb] { ctx.fill(Path(ellipseIn: CGRect(x: q.x - 3, y: q.y - 3, width: 6, height: 6)), with: .color(col)) }
            if l.label, hypot(pb.x - pa.x, pb.y - pa.y) > 90 {
                tag(ctx, at: CGPoint(x: (pa.x + pb.x) / 2, y: (pa.y + pb.y) / 2), TimeGridCon.nice(l.tag), bg: l.kind.color ?? theme.textPrimary, fg: .white)
            }
        }
    }

    private func edge(_ r: CGRect, toward p: CGPoint) -> CGPoint {
        let dx = p.x - r.midX, dy = p.y - r.midY
        let k = min(abs((r.width / 2) / (dx == 0 ? 1e-6 : dx)), abs((r.height / 2) / (dy == 0 ? 1e-6 : dy)), 1)
        return CGPoint(x: r.midX + dx * k, y: r.midY + dy * k)
    }

    private func tag(_ ctx: GraphicsContext, at p: CGPoint, _ text: String, bg: Color, fg: Color) {
        let t = ctx.resolve(Text(text).font(.karst(size: 11, weight: .medium)).foregroundStyle(fg))
        let sz = t.measure(in: CGSize(width: 400, height: 40))
        let r = CGRect(x: p.x - sz.width / 2 - 8, y: p.y - 10, width: sz.width + 16, height: 20)
        ctx.fill(Path(roundedRect: r, cornerRadius: 10), with: .color(bg))
        ctx.draw(t, at: p, anchor: .center)
    }

    // MARK: Group pills: the name (drag to move the group, tap to rename), shared traits, + Maybe

    @ViewBuilder func conGroupPills(_ c: TimeGridCamera, _ f: CGRect) -> some View {
        if let con = store.con {
            ZStack(alignment: .topLeading) {
                ForEach(con.groups, id: \.id) { g in
                    if let b = groupBox(g.slugs) {
                        let r = c.toScreen(b.insetBy(dx: -16, dy: -16))
                        groupRow(g)
                            .fixedSize()
                            .offset(x: max(r.minX, f.minX + 12), y: max(r.minY - 32, f.minY + 12))
                    }
                }
            }
        }
    }

    private func groupMeta(_ g: CanvasDoc.Group) -> (traits: [ConFeature], maybe: Item?) {
        conFeatures.prepare(items)
        var common: [String: ConFeature]?
        for s in g.slugs {
            guard let i = slugIndex[s] else { continue }
            let m = Dictionary(conFeatures.feats(items[i]).map { ($0.f, $0) }, uniquingKeysWith: { a, _ in a })
            common = common.map { $0.filter { m[$0.key] != nil } } ?? m
        }
        let traits = Array((common.map { Array($0.values) } ?? []).sorted { $0.kind.weight > $1.kind.weight }.filter { $0.tag.lowercased() != g.name.lowercased() }.prefix(2))
        let on = Set(store.con?.pos.keys.map { $0 } ?? []).union(conNo[g.id] ?? [])
        return (traits, conFeatures.maybe(for: g, onCanvas: on, items: items))
    }

    private func groupRow(_ g: CanvasDoc.Group) -> some View {
        let meta = groupMeta(g)
        return HStack(spacing: 6) {
            Text(g.name)
                .font(.karst(size: 12))
                .foregroundStyle(theme.accentColor)
                .padding(.horizontal, 10).frame(height: 24)
                .background(Capsule().fill(theme.surfaceRaised.opacity(0.85)))
                .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                .contentShape(Capsule())
                .onTapGesture { renameText = g.name; renameGroup = g.id }
                .gesture(DragGesture(minimumDistance: 4)
                    .onChanged { v in conMoveGroup(g, by: v.translation) }
                    .onEnded { _ in conEndGroupMove(g) })
                .help("Drag to move the group, click to rename")
            ForEach(meta.traits, id: \.f) { t in
                HStack(spacing: 6) {
                    Circle().fill(t.kind.color ?? theme.textSecondary).frame(width: 6, height: 6)
                    Text(TimeGridCon.nice(t.tag)).font(.karst(size: 12)).foregroundStyle(theme.textSecondary)
                }
                .padding(.horizontal, 10).frame(height: 24)
                .background(Capsule().fill(theme.surfaceRaised.opacity(0.85)))
                .overlay(Capsule().stroke(theme.border, lineWidth: 1))
            }
            if let m = meta.maybe {
                Button { conAcceptMaybe(m, into: g) } label: {
                    Text("+ Maybe: " + Self.shortTitle(m.title.isEmpty ? (m.domain ?? "") : m.title))
                        .font(.karst(size: 12)).foregroundStyle(theme.textSecondary)
                        .padding(.horizontal, 10).frame(height: 24)
                        .overlay(Capsule().stroke(theme.border, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                }
                .buttonStyle(.plain)
                .help("Shares a few things with this group. Click to add it.")
                Button { conNo[g.id, default: []].insert(m.slug) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(theme.textSecondary)
                        .frame(width: 24, height: 24).overlay(Circle().stroke(theme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Not related")
            }
        }
    }

    private func conAcceptMaybe(_ it: Item, into g: CanvasDoc.Group) {
        guard var con = store.con, let b = groupBox(g.slugs), let gi = con.groups.firstIndex(where: { $0.id == g.id }) else { return }
        let h = Self.cardHeight(it)
        var p = CGPoint(x: (b.maxX + 24).rounded(), y: b.minY.rounded())
        let r = CGRect(origin: p, size: CGSize(width: Self.col, height: h))
        if layout.cards.contains(where: { $0.rect.intersects(r) }) {
            let f = frameRect(size)
            p = TimeGridCon.loosePlace([(it.slug, h)], avoid: [calLayout.headerRect] + layout.cards.map(\.rect), seed: 3, r0: 0, aspect: f.width / max(1, f.height))[it.slug] ?? p
        }
        con.pos[it.slug] = p
        con.groups[gi].slugs.append(it.slug)
        con.edited = true
        store.con = con
        store.conPersist([it.slug])
        layout = conLayout()
        updateLabel(force: true)
    }

    private func conMoveGroup(_ g: CanvasDoc.Group, by t: CGSize) {
        guard let con = store.con else { return }
        if groupDrag?.id != g.id { groupDrag = (g.id, con.pos.filter { g.slugs.contains($0.key) }) }
        guard let from = groupDrag?.from else { return }
        for (slug, p) in from {
            guard let i = slugIndex[slug], let ci = layout.cardOfItem[i] else { continue }
            layout.move(card: ci, to: CGPoint(x: (p.x + t.width / cam.k).rounded(), y: (p.y + t.height / cam.k).rounded()))
        }
    }

    private func conEndGroupMove(_ g: CanvasDoc.Group) {
        guard var con = store.con else { return }
        groupDrag = nil
        for slug in g.slugs { if let i = slugIndex[slug], let ci = layout.cardOfItem[i] { con.pos[slug] = layout.cards[ci].rect.origin } }
        con.edited = true
        store.con = con
        store.conPersist(g.slugs)
        layout = conLayout()
        updateLabel(force: true)
    }

    func conRenameGroup(_ id: String, _ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, var con = store.con, let gi = con.groups.firstIndex(where: { $0.id == id }) else { return }
        con.groups[gi].name = n; con.edited = true
        store.con = con
        store.conPersist([])
    }
}

#if DEBUG
extension TimeGridView {
    /// `-screenshotConGroup`: the first two saves grouped; `-screenshotConHover`: lines for the save with the most.
    /// The task only waits (it holds an old copy of the view); `conShot` runs on the live one.
    func conScreenshotState() async {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-screenshotConGroup") || args.contains("-screenshotConHover") else { return }
        try? await Task.sleep(for: .seconds(2.5))
        conShotToken += 1
    }

    func conShot() {
        let args = ProcessInfo.processInfo.arguments
        guard constellation, layout.cards.count >= 3 else { print("con shot: no cards"); return }
        if args.contains("-screenshotConGroup"), var con = CanvasStore.shared.con {
            let a = items[layout.cards[0].index].slug, b = items[layout.cards[1].index].slug
            con.groups = [.init(id: "shot", name: "Typographic", slugs: [a, b])]
            if var p = con.pos[a] { p.x += 216; con.pos[b] = p }
            CanvasStore.shared.con = con
        }
        if args.contains("-screenshotConHover") {
            conFeatures.prepare(items)
            var best = (0, 0)
            for i in layout.cards.indices {
                var n = 0
                for j in layout.cards.indices where j != i { if conFeatures.rel(items[layout.cards[i].index], items[layout.cards[j].index]).score >= 1.8 { n += 1 } }
                if n > best.1 { best = (i, n) }
            }
            print("con shot: hover \(best.0) lines \(best.1)")
            hoverCard = best.0
        }
    }
}
#endif
