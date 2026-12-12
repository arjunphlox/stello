//
//  EnrichmentPrompts.swift
//  Senapso
//
//  On-device enrichment prompts for Apple FoundationModels (@Generable guided
//  generation, SystemLanguageModel). Three jobs, all on-device:
//
//    1. Vision tags  (style / mood)  — from the item's cover image. Colours come
//       from the pixels instead (ImageInsights.swift), not from the model.
//    2. Snippets     (3–5 standalone quotes) — from the page text / summary
//    3. Why-saved    (3 kebab-case reasons)  — from the page text / summary
//
//  Output mirrors the Senapso web app's enrichment contract exactly
//  (src/routes/enrich.js). Vision categories are STRICTLY style / mood.
//
//  Winning bake-off variant: "B+C hybrid" — open free-`String` tags with rich,
//  example-laden @Guide descriptions (vocabulary stays open and emits the exact
//  contract strings like "3d"/"hand-drawn"), PLUS one worked exemplar per job in
//  the instruction string (the highest-leverage quality lever on a ~3B model).
//  Hard structural constraints (.count / .range / .element) are carried
//  by GenerationGuide so guided generation fills the schema reliably; a final
//  normalize() backstop clamps/rounds/cleans every value before persistence,
//  matching the web app's JS post-processing.
//
//  NOTE: @Generable enums were deliberately NOT used for tags — case serialization
//  (raw value vs Swift case name) is ambiguous and risks emitting "threeD" instead
//  of "3d", and an enum would freeze the open design vocabulary. Free String + rich
//  guides + post-processing is the safer, contract-faithful choice.

import CoreGraphics
import Foundation
import FoundationModels

// MARK: - Weight / text normalization (hard backstop, mirrors enrich.js)

@available(macOS 27.0, iOS 27.0, *)
enum EnrichmentNormalize {

    /// Clamp to [0,1] and round to 2 decimals.
    nonisolated static func weight(_ value: Double) -> Double {
        let clamped = min(1.0, max(0.0, value))
        return (clamped * 100).rounded() / 100
    }

    /// Lowercase + trim a tag. Tags are single words or internally-hyphenated. The small
    /// model sometimes writes the weight into the name too ("typography-0.9",
    /// "playful 0.8", "calm: .7", "bold (0.6)"); that trailing score is cut off, since
    /// the weight has its own field. Names that merely end in a digit ("3d", "web3") stay.
    nonisolated static func tag(_ raw: String) -> String {
        let lowered = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return lowered
            .replacingOccurrences(of: #"(?:^|[\s_:=(-]+)[01]?\.\d+\)?$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Trim a snippet, strip wrapping quotes, drop ellipses, cap at 200 chars, then reject
    /// anything that reads as structure rather than prose (guided generation occasionally
    /// schema-echoes — e.g. `{"type": "object", ...}` or a bare `{` — instead of real text).
    nonisolated static func snippet(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = s.first, let last = s.last,
           (first == "\"" || first == "“") && (last == "\"" || last == "”") {
            s = String(s.dropFirst().dropLast())
        }
        s = s.replacingOccurrences(of: "…", with: "")
             .replacingOccurrences(of: "...", with: "")
             .trimmingCharacters(in: .whitespacesAndNewlines)
        if s.count > 200 { s = String(s.prefix(200)).trimmingCharacters(in: .whitespacesAndNewlines) }

        guard !isSchemaEcho(s) else { return "" }
        return s
    }

    /// Detects JSON-schema-shaped or code-shaped output masquerading as a snippet.
    nonisolated private static func isSchemaEcho(_ s: String) -> Bool {
        if s.hasPrefix("{") || s.hasPrefix("[") { return true }
        if s.contains(#""type""#) || s.contains(#""snippets""#) || s.contains(#""description":"#) { return true }
        if s.count < 15 { return true }
        let letterCount = s.filter { $0.isLetter }.count
        if Double(letterCount) < Double(s.count) / 2 { return true }
        // Prose has words: a real quote is ≥3 of them. Kills CSS/code tokens the model
        // quoted verbatim from page text (e.g. "--tw-border-spacing-x:0;--tw-border-spacing-y:0;").
        if s.split(separator: " ").count < 3 { return true }
        // CSS declarations: custom-property or `prop: value;` runs without sentence shape.
        if s.contains("--") && s.contains(":") && s.contains(";") { return true }
        return false
    }

    /// Lowercase kebab-case, alnum + single hyphens, ≤4 word-segments.
    nonisolated static func reason(_ raw: String) -> String {
        let lowered = raw.lowercased()
        let kebab = lowered
            .replacingOccurrences(of: "[^a-z0-9\\- ]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: "-", options: .regularExpression)
            .replacingOccurrences(of: "-{2,}", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return kebab.split(separator: "-").prefix(4).joined(separator: "-")
    }
}

// MARK: - 1. Vision tags  (style / mood ONLY)

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "A descriptive tag with a 0–1 weight.")
struct WeightedTag: Equatable, Sendable {

    @Guide(description: """
    A single lowercase tag — one word, or two words joined by a hyphen. Be SPECIFIC \
    and DESCRIPTIVE, never generic. No sentences, no punctuation other than an internal hyphen.
    """)
    var tag: String

    @Guide(description: """
    How strongly this tag applies, 0.0 (barely present) to 1.0 (dominant / certain). \
    For styles, how strongly the style reads; for moods, your confidence.
    """, .range(0.0...1.0))
    var weight: Double
}

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: """
Visual tags read directly from the cover image of a saved design reference. Exactly \
two categories — style, mood — describing what the IMAGE looks like.
""")
struct VisionTags: Equatable, Sendable {

    @Guide(description: """
    The 1 to 3 visual styles, strongest first. Draw from design-language terms such as: \
    minimalist, brutalist, editorial, geometric, organic, typographic, illustrated, \
    photographic, 3d, hand-drawn, flat, retro, futuristic, grunge. Use an equally precise \
    term if it fits better, but stay in the design-style register (avoid vague words like \
    "modern" or "nice"). Weight = how strongly the style reads.
    """, .count(1...3))
    var style: [WeightedTag]

    @Guide(description: """
    The 1 to 2 emotional tones the image conveys, strongest first: dark, vibrant, elegant, \
    playful, calm, energetic, moody, warm, cool, dramatic, professional, whimsical. Pick \
    the tone a viewer FEELS, not the subject matter. Weight = your confidence.
    """, .count(1...2))
    var mood: [WeightedTag]

    func normalized() -> VisionTags {
        func fix(_ tags: [WeightedTag]) -> [WeightedTag] {
            tags.map { WeightedTag(tag: EnrichmentNormalize.tag($0.tag),
                                   weight: EnrichmentNormalize.weight($0.weight)) }
        }
        return VisionTags(style: fix(style), mood: fix(mood))
    }
}

// MARK: - 2. Snippets

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: """
The most quotable, self-contained passages from a saved page — the lines a designer \
would want resurfaced later.
""")
struct SnippetSet: Equatable, Sendable {

    @Guide(description: """
    3 to 5 standalone quotes lifted from the page text, most insightful first. For each: \
    copy the source wording faithfully; keep it to 200 characters or fewer; make it a \
    COMPLETE sentence or thought, never trailing off; do NOT add ellipses ("…" or "...") \
    or bracketed edits; skip navigation, cookie notices, ads, and author bios. Prefer \
    concrete claims, definitions, principles, or memorable turns of phrase.
    """, .count(3...5))
    var snippets: [String]

    func normalized() -> SnippetSet {
        SnippetSet(snippets: snippets.map(EnrichmentNormalize.snippet).filter { !$0.isEmpty })
    }
}

// MARK: - 3. Why-saved

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: """
Short, specific guesses at WHY a designer bookmarked this page — reusable library tags, \
not sentences.
""")
struct WhySavedSet: Equatable, Sendable {

    @Guide(description: """
    Exactly 3 reasons a designer might have saved this page, most likely first. Each is a \
    lowercase kebab-case tag of AT MOST 4 words joined by hyphens — concrete and \
    design-specific. Good: color-palette-inspiration, grid-system-reference, \
    typography-pairing, onboarding-pattern, motion-easing-study, pricing-page-layout. \
    Bad (too vague): inspiration, good-design, interesting, cool-website. Name the SPECIFIC \
    craft takeaway, not a generic feeling.
    """, .count(3))
    var reasons: [String]

    func normalized() -> WhySavedSet {
        WhySavedSet(reasons: reasons.map(EnrichmentNormalize.reason).filter { !$0.isEmpty })
    }
}

// MARK: - 4. Music title parse (kind-dispatched — YouTube-sourced music only)

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "Parsed artist/track/version/film from a compound YouTube music upload title.")
struct MusicTitleParse: Equatable, Sendable {

    @Guide(description: """
    The performing artist's name, ONLY when the title states one clearly in the Western \
    "Artist - Track" convention. Leave nil for Indian film-music titles, which name cast, \
    singers, and composer separately rather than a single "artist".
    """)
    var artist: String?

    @Guide(description: """
    The clean song/track title with descriptors stripped — drop suffixes like "Official \
    Video", "Video Song", "Official Audio", "Lyrical Video".
    """)
    var track: String?

    @Guide(description: """
    The version/context the title marks, if any: live, cover, remaster, acoustic, remix. \
    Nil when the title doesn't mark one.
    """)
    var version: String?

    @Guide(description: """
    The film/movie this song is from — ONLY when the title follows Indian film-music grammar \
    ("song title | film | cast | singers | composer"). Nil for titles with no film context.
    """)
    var film: String?
}

// MARK: - 5. Product name/brand guess (kind-dispatched — Instagram / bare-image products only)

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "A best guess at the product name and brand behind a saved Instagram post or image file.")
struct ProductNameGuess: Equatable, Sendable {

    @Guide(description: """
    The product's name as a shop would list it — short, no emoji, no hashtags, no price, \
    no call to action ("link in bio", "shop now"). Nil when the text doesn't name a product.
    """)
    var productName: String?

    @Guide(description: """
    The brand or maker of the product, ONLY when the text names one (often an @mention or \
    a capitalised name). Nil when unsure — never use the posting account as the brand \
    unless the text says it makes the product.
    """)
    var brand: String?
}

// MARK: - 6. AI-art prompt guess (kind-dispatched — AI-art posts with no readable prompt)

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "A best guess at the text-to-image prompt behind a saved AI-art post.")
struct PostPromptGuess: Equatable, Sendable {

    @Guide(description: """
    The prompt as the artist would have typed it into the image model: comma-separated \
    subject, style, medium and lighting phrases, plus any parameters the post shows \
    (e.g. --ar 3:2). No hashtags, no emoji, no "link in bio". Nil when the post text says \
    too little about the image to guess.
    """)
    var prompt: String?
}

// MARK: - 7. Tool facts guess (kind-dispatched — tools with no platforms / pricing read)

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "A best guess at which platforms a saved software tool runs on and how it is priced.")
struct ToolFactsGuess: Equatable, Sendable {

    @Guide(description: """
    The platforms the tool runs on, ONLY as the page states them, each one of: macOS, iOS, \
    iPadOS, watchOS, visionOS, Windows, Linux, Android, Web. "Download for Mac" means macOS; \
    "runs in your browser" or a sign-up-and-use web app means Web. Empty when the page doesn't \
    say.
    """, .count(0...6))
    var platforms: [String]

    @Guide(description: """
    How the tool is priced, exactly one of: free, paid, freemium, open source. freemium = a \
    free plan plus paid plans; open source = the code is published under an open licence. \
    Nil when the page doesn't say.
    """)
    var pricing: String?
}

// MARK: - 8. Article digest (kind-dispatched — articles with no summary yet)

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "A short summary of a saved article and, for a tutorial, the technologies it uses.")
struct ArticleDigest: Equatable, Sendable {

    @Guide(description: """
    Two or three plain sentences saying what the article argues or teaches — its main point \
    and the key takeaway, in your own words. No "This article…" opener, no marketing tone, \
    no quotes, at most 400 characters.
    """)
    var summary: String

    @Guide(description: """
    For a tutorial or how-to only: the libraries, languages and tools it actually uses, as \
    their usual names (three.js, GSAP, React, WebGL, GLSL, CSS, SwiftUI, Rive, Figma). At \
    most 5, most central first. Empty for an essay, news story or opinion piece.
    """, .count(0...5))
    var techStack: [String]
}

// MARK: - 9. Course facts guess (kind-dispatched — courses with no format / length / topics read)

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "A best guess at how a saved online course is run, how long it is and what it teaches.")
struct CourseFactsGuess: Equatable, Sendable {

    @Guide(description: """
    How the course is run, exactly one of: self-paced, cohort, program, video series, \
    workshop. cohort = a group starts together with live sessions on set dates; self-paced = \
    recorded lessons you take any time; program = a multi-course track or certificate; \
    workshop = a single live session or short hands-on event. Nil when the page doesn't say.
    """)
    var format: String?

    @Guide(description: """
    The course length as the page states it, short: "5 hours", "6 weeks", "3 days". Nil when \
    the page doesn't say — never estimate it.
    """)
    var durationText: String?

    @Guide(description: """
    The skills or subjects the course teaches, as short names (Figma, Auto layout, \
    Typography, React, Motion design). At most 5, most central first.
    """, .count(0...5))
    var topics: [String]
}

// MARK: - 10. Book facts guess (kind-dispatched — books with no author read)

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "A best guess at who wrote a saved book and when it was published.")
struct BookFactsGuess: Equatable, Sendable {

    @Guide(description: """
    The book's author or authors as the page names them, full names ("Thomas H. Cormen", \
    "Ursula K. Le Guin"). Never the publisher, translator, illustrator, reviewer or the \
    store. At most 4, in the order the page lists them; empty when the page doesn't say.
    """, .count(0...4))
    var authors: [String]

    @Guide(description: """
    The year the book (this edition) was published, as the page states it, e.g. 2009. Nil \
    when the page doesn't say — never estimate it.
    """)
    var year: Int?
}

// MARK: - Canvas group sum-up

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "What ties a group of saves on a canvas together.")
struct GroupSumUp: Equatable, Sendable {

    @Guide(description: """
    A short name for the group, 1 to 3 words, sentence case, no quotes, no punctuation \
    at the end. Name the shared idea, not the kind of save ("Warm ceramic packaging", \
    not "Links").
    """)
    var name: String

    @Guide(description: """
    One or two plain sentences, 200 characters or fewer, on what these saves have in \
    common and how they differ. Concrete words only; no hype, no "this collection".
    """)
    var summary: String
}

// MARK: - Folder or view sum-up

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "Three short lines on what a folder or view of saves holds.")
struct SetSumUp: Equatable, Sendable {

    @Guide(description: """
    One plain sentence, 140 characters or fewer: the main kinds of saves and what they are \
    about, using the kinds, shares and subjects given. Keep the percentages as given.
    """)
    var holds: String

    @Guide(description: """
    One plain sentence, 120 characters or fewer, on its main colours, using only the \
    colours and shares given. When no colours are given, say the colours are not read yet.
    """)
    var colours: String

    @Guide(description: """
    One plain sentence, 140 characters or fewer, that starts "Odd one out:" then the odd \
    save's title exactly as given, and why it stands apart, from the reason given.
    """)
    var oddOneOut: String
}

// MARK: - Search suggestions

@available(macOS 27.0, iOS 27.0, *)
@Generable(description: "Words to try in a search of a designer's saved links.")
struct SearchWordSet: Equatable, Sendable {

    @Guide(description: """
    8 to 12 SINGLE lowercase words (never phrases) that a matching save's title, summary \
    or tags would likely contain: synonyms, closely related things, near colour shades. \
    Specific nouns and adjectives only. Never generic words such as design, style, visual, \
    inspiration, aesthetic, pattern, colour, image, layout or text.
    """, .count(8...12))
    var words: [String]
}

// MARK: - Instruction strings (each carries ONE worked exemplar)

@available(macOS 27.0, iOS 27.0, *)
enum EnrichmentInstructions {

    static let groupSumUp = """
    You look at a small group of saves a designer put together on a canvas: links, \
    images, products, fonts, places. Say what ties them together. Use only what the \
    titles and notes say; never invent facts. Example: "Aesop Hand Balm (amber bottle, \
    apothecary label)", "Le Labo Santal 33 (typewriter label)", "Diptyque candle (oval \
    label)" → name "Apothecary labels", summary "Fragrance and care brands with \
    old-pharmacy labels; Le Labo leans typewritten, Diptyque and Aesop lean classic."
    """

    static let setSumUp = """
    You sum up a folder or view of saves a designer keeps: links, images, products, fonts, \
    places. You get counted facts. Write three short plain lines from them. Use only the \
    facts given; never invent saves, numbers or colours; no hype, no "this collection". \
    Example facts: "312 saves. Kinds: Website 61%, Typeface 22%, Product 9%. Subjects: \
    branding, packaging, typography. Colours: black 44%, cream 21%, red 9%. Odd one out: \
    "Sourdough starter guide", the only Article, about baking." → holds "Mostly websites \
    (61%) and typefaces (22%), about branding, packaging and type.", colours "Mostly \
    black (44%) and cream (21%), with some red.", oddOneOut "Odd one out: Sourdough \
    starter guide, the only article, about baking."
    """

    static let searchWords = """
    You help someone search their own library of saved links (design, type, products, \
    places, tools). Given what they typed, suggest single words they could search for \
    instead to find what they mean. Example: "a place that sells cappuccino" → coffee, \
    cafe, espresso, barista, latte, roastery, bakery, mug.
    """

    static let vision = """
    You are Senapso's visual tagger. You look at a single cover image from a designer's \
    personal reference library and describe what you SEE — its visual style and \
    emotional mood — so the designer can rediscover it later by feel.

    Rules:
    • Return exactly two categories: style, mood. Never invent others (no colours).
    • Tag the IMAGE itself, not any text or logo it depicts.
    • Order each category strongest-first; weight every tag 0.0–1.0.
    • Be decisive: a confident specific tag beats a hedged generic one.

    Worked example — a dark editorial magazine spread, cream serif headlines on near-black \
    pages, you would return roughly:
      style: tag "editorial" weight 0.85, tag "typographic" weight 0.6
      mood: tag "dramatic" weight 0.7, tag "elegant" weight 0.5
    Note: the dominant element gets the highest weight, the weight goes only in the weight \
    field (never inside the tag name), and nothing outside style/mood appears. Tag the \
    provided image the same way.
    """

    static let snippets = """
    You are Senapso's quote-finder. From the text of a saved page, pull the 3 to 5 passages \
    most worth resurfacing — the sentences a designer would screenshot.

    Rules:
    • Copy the source wording faithfully; do not paraphrase or summarize.
    • Each snippet is 200 characters or fewer and a complete thought.
    • No ellipses, no "...", no bracketed insertions, no trailing fragments.
    • Skip nav, cookie banners, ads, author bios, and generic marketing filler.

    Worked example — given an essay on spacing in UI containing:
      "...most teams pick a base unit too late. An 8px grid isn't about pixels, it's about \
    removing a hundred tiny decisions so the team argues about the right things. Whitespace \
    is the cheapest way to signal quality..."
    you would return snippets like:
      1. An 8px grid isn't about pixels, it's about removing a hundred tiny decisions so the \
    team argues about the right things.
      2. Whitespace is the cheapest way to signal quality.
    Note: each is a full self-contained sentence, under 200 chars, no "...". Do the same for \
    the provided text.
    """

    static let whySaved = """
    You are Senapso's intent-guesser. Infer WHY a designer bookmarked this page and express \
    each reason as a reusable library tag.

    Rules:
    • Output exactly 3 reasons, most likely first.
    • Each is lowercase kebab-case, at most 4 hyphen-joined words.
    • Name the specific craft takeaway, never a vague feeling like "inspiration" or "cool".

    Worked example — a case study showing a SaaS dashboard's empty states and a muted \
    teal/charcoal palette, you would return:
      empty-state-pattern
      dashboard-layout-reference
      muted-palette-inspiration
    Note: each is hyphenated, lowercase, ≤4 words, and names something reusable a designer \
    would search for. Do the same for the provided text.
    """

    static let musicTitleParse = """
    You are Senapso's music-title parser. YouTube uploads pack multiple facts into one title \
    string; pull out the artist, clean track title, version, and (for Indian film music) the \
    film.

    Rules:
    • "Artist - Track" is the Western convention: everything before " - " is the artist.
    • Indian film-music titles follow "Track - Video Song | Film | Cast | Singers | Composer" \
    — the pipe-separated segments are metadata, not an artist name; the first pipe segment \
    is the film, and there is no single "artist" (cast/singers/composer are separate people).
    • version is live/cover/remaster/acoustic/remix if the title marks one, else nil.
    • Never invent a value — leave a field nil if the title doesn't support it.

    Worked example — "Thassadiya - Video Song | Maa Inti Bangaaram | Samantha | Chinmayi | \
    Punya | Santhosh Narayanan" you would return:
      artist: nil
      track: Thassadiya
      version: nil
      film: Maa Inti Bangaaram
    Note: "Video Song" is a descriptor, not the track name or an artist; "Maa Inti Bangaaram" \
    is the film, and the cast/singer/composer names are dropped (not modeled here). Parse the \
    provided title the same way.
    """

    static let productGuess = """
    You are Senapso's product reader. The user saved a product from an Instagram post or a \
    bare image file, so there is no shop data — only a caption and/or a filename. Guess the \
    product's name and its brand.

    Rules:
    • productName is what a shop would list: short, plain words, no emoji, hashtags, prices \
    or calls to action.
    • brand only when the text names the maker; otherwise nil.
    • A filename slug reads as words: hyphens and underscores are spaces, trailing numbers \
    are image counters.
    • Never invent a value — leave a field nil if the text doesn't support it.

    Worked example — Caption: "Desk upgrade 🔥 the @stuffcool Mag Dock keeps every cable \
    in place. Link in bio! #desksetup" you would return:
      productName: Mag Dock
      brand: Stuffcool
    Note: the emoji, hashtag and "Link in bio" are dropped; @stuffcool is the maker, so it \
    is the brand. Read the provided text the same way.
    """

    static let postPromptGuess = """
    You are Senapso's prompt reader. The user saved an AI-generated image post (Midjourney, \
    Stable Diffusion and similar) whose text doesn't spell out the prompt. Guess the prompt \
    the artist most likely used.

    Rules:
    • Write it the way image prompts are written: short comma-separated phrases for the \
    subject, style, medium, lighting and palette.
    • Use only what the post text says or clearly implies; keep any parameters it mentions.
    • No hashtags, emoji, @mentions or calls to action.
    • Never invent a value — return nil if the text says too little about the image.

    Worked example — Model: Midjourney. Post text: "Brutalist library at dusk, made with \
    #midjourney v6 🔥 #aiart #architecture" you would return:
      prompt: brutalist library at dusk, concrete architecture, soft dusk light, cinematic
    Note: the hashtags and emoji are dropped and the visible subject becomes prompt \
    phrases. Read the provided post the same way.
    """

    static let toolFactsGuess = """
    You are Senapso's tool reader. The user saved a software tool's web page that has no \
    structured data. From the page text, say which platforms the tool runs on and how it is \
    priced.

    Rules:
    • Platforms only from what the text states: download buttons, "available on", system \
    requirements, "works in your browser". Use the names macOS, iOS, iPadOS, watchOS, visionOS, \
    Windows, Linux, Android, Web.
    • Pricing is one of free, paid, freemium, open source — only when the text says so \
    (a pricing section, "free forever", "$8/month", "MIT licensed").
    • Never invent a value — leave platforms empty and pricing nil if the text doesn't say.

    Worked example — Page text: "Raycast — your shortcut to everything. Download for Mac. \
    Free for personal use. Pro: $8/month for AI and cloud sync." you would return:
      platforms: [macOS]
      pricing: freemium
    Note: "Download for Mac" gives macOS; a free tier plus a paid Pro plan is freemium. Read \
    the provided text the same way.
    """

    static let articleDigest = """
    You are Senapso's article reader. The user saved an article, essay, news story or \
    tutorial. From its text, write a short summary and — only for a tutorial — list the \
    technologies it uses.

    Rules:
    • The summary is 2–3 plain sentences: the main point and the takeaway, in your own words.
    • Ignore navigation, cookie notices, newsletter sign-ups, comments and author bios.
    • techStack only names technologies the tutorial actually builds with; leave it empty \
    for anything that isn't a tutorial or how-to.
    • Never invent a value.

    Worked example — Article text: "In this tutorial we build an infinite image slider with \
    GSAP and a bit of CSS. We'll use GSAP's Observer plugin for drag and wheel input, then \
    add a WebGL shader for the distortion…" you would return:
      summary: Builds an infinite, draggable image slider, using GSAP's Observer plugin for \
    drag and wheel input and a WebGL shader for a distortion effect on movement.
      techStack: [GSAP, CSS, WebGL]
    Note: the summary says what you end up with and how; techStack names only what the \
    tutorial uses. Read the provided text the same way.
    """

    static let courseFactsGuess = """
    You are Senapso's course reader. The user saved an online course's page. From its text, \
    say how the course is run, how long it is and what it teaches.

    Rules:
    • format is one of self-paced, cohort, program, video series, workshop — only when the \
    text says so (cohort dates, "live sessions", "learn at your own pace", "a 3-course \
    certificate", "a 2-hour workshop").
    • durationText only as the text states it ("5 hours of video", "6 weeks"); never estimate.
    • topics are the skills or subjects taught, as short names, at most 5.
    • Ignore navigation, testimonials, FAQs about refunds and instructor bios.
    • Never invent a value — leave format and durationText nil if the text doesn't say.

    Worked example — Page text: "Design Systems in Figma. Join the next cohort on March 3 — \
    six weeks of live sessions covering variables, components and auto layout." you would \
    return:
      format: cohort
      durationText: 6 weeks
      topics: [Design systems, Figma, Variables, Components, Auto layout]
    Note: a start date plus live sessions is a cohort; the length is the six weeks the text \
    states. Read the provided text the same way.
    """

    static let bookFactsGuess = """
    You are Senapso's book reader. The user saved a page about one book (a store, catalogue \
    or publisher page). From its text, say who wrote the book and the year it was published.

    Rules:
    • authors are the people who wrote the book, as the page names them — never the \
    publisher, translator, illustrator, foreword writer, reviewer or the store.
    • year only as the text states it (a publication date or "first published 2009"); never \
    estimate it, and never use a review or copyright-notice date for another book.
    • Ignore navigation, recommendations ("customers also bought"), reviews and ads.
    • Never invent a value — leave authors empty and year nil if the text doesn't say.

    Worked example — Page text: "Introduction to Algorithms, third edition. By Thomas H. \
    Cormen, Charles E. Leiserson, Ronald L. Rivest and Clifford Stein. The MIT Press, \
    July 2009. 1312 pages. Customers also bought: Clean Code by Robert C. Martin." you \
    would return:
      authors: [Thomas H. Cormen, Charles E. Leiserson, Ronald L. Rivest, Clifford Stein]
      year: 2009
    Note: the four names after "By" are the authors; Robert C. Martin is a recommendation, \
    not an author. Read the provided text the same way.
    """
}

// MARK: - Runner — session factories + typed call sites

@available(macOS 27.0, iOS 27.0, *)
enum EnrichmentRunner {

    static func sumUpGroup(_ saves: String) async throws -> GroupSumUp {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.groupSumUp)
        let response = try await session.respond(to: "Saves:\n\(saves)", generating: GroupSumUp.self)
        let r = response.content
        let clean = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"“”."))) }
        return GroupSumUp(name: clean(r.name), summary: String(r.summary.trimmingCharacters(in: .whitespacesAndNewlines).prefix(240)))
    }

    static func sumUpSet(_ facts: String) async throws -> SetSumUp {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.setSumUp)
        let response = try await session.respond(
            to: "Facts:\n\(facts)",
            generating: SetSumUp.self,
            options: GenerationOptions(sampling: .greedy)
        )
        let r = response.content
        let clean = { (s: String, n: Int) in String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(n)) }
        return SetSumUp(holds: clean(r.holds, 180), colours: clean(r.colours, 160), oddOneOut: clean(r.oddOneOut, 200))
    }

    static func suggestSearchWords(for query: String) async throws -> [String] {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.searchWords)
        let response = try await session.respond(
            to: "Search: \(query)",
            generating: SearchWordSet.self,
            options: GenerationOptions(sampling: .greedy)
        )
        return response.content.words
    }

    static func enrichVision(cover: CGImage) async throws -> VisionTags {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.vision)
        let response = try await session.respond(generating: VisionTags.self) {
            "Tag this cover image."
            Attachment(cover)
        }
        return response.content.normalized()
    }

    static func enrichSnippets(pageText: String) async throws -> [String] {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.snippets)
        let response = try await session.respond(
            to: "Page text:\n\n\(pageText)",
            generating: SnippetSet.self
        )
        return response.content.normalized().snippets
    }

    static func enrichWhySaved(pageText: String) async throws -> [String] {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.whySaved)
        let response = try await session.respond(
            to: "Page text:\n\n\(pageText)",
            generating: WhySavedSet.self
        )
        return response.content.normalized().reasons
    }

    static func enrichMusicTitle(rawTitle: String, channel: String?) async throws -> MusicTitleParse {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.musicTitleParse)
        var prompt = "Title: \(rawTitle)"
        if let channel, !channel.isEmpty { prompt += "\nChannel: \(channel)" }
        let response = try await session.respond(to: prompt, generating: MusicTitleParse.self)
        return response.content
    }

    static func guessProduct(caption: String?, filename: String?) async throws -> ProductNameGuess {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.productGuess)
        var lines: [String] = []
        if let caption, !caption.isEmpty { lines.append("Caption: \(String(caption.prefix(1_500)))") }
        if let filename, !filename.isEmpty { lines.append("Filename: \(filename)") }
        let response = try await session.respond(to: lines.joined(separator: "\n"), generating: ProductNameGuess.self)
        return response.content
    }

    static func guessPrompt(text: String?, aiModel: String?) async throws -> PostPromptGuess {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.postPromptGuess)
        var lines: [String] = []
        if let aiModel, !aiModel.isEmpty { lines.append("Model: \(aiModel)") }
        if let text, !text.isEmpty { lines.append("Post text: \(String(text.prefix(1_500)))") }
        let response = try await session.respond(to: lines.joined(separator: "\n"), generating: PostPromptGuess.self)
        return response.content
    }

    static func guessToolFacts(text: String) async throws -> ToolFactsGuess {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.toolFactsGuess)
        let response = try await session.respond(
            to: "Page text: \(String(text.prefix(1_500)))",
            generating: ToolFactsGuess.self
        )
        return response.content
    }

    static func summarizeArticle(text: String) async throws -> ArticleDigest {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.articleDigest)
        let response = try await session.respond(
            to: "Article text: \(String(text.prefix(3_000)))",
            generating: ArticleDigest.self
        )
        return response.content
    }

    static func guessCourseFacts(text: String) async throws -> CourseFactsGuess {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.courseFactsGuess)
        let response = try await session.respond(
            to: "Page text: \(String(text.prefix(2_000)))",
            generating: CourseFactsGuess.self
        )
        return response.content
    }

    static func guessBookFacts(text: String) async throws -> BookFactsGuess {
        let session = LanguageModelSession(instructions: EnrichmentInstructions.bookFactsGuess)
        let response = try await session.respond(
            to: "Page text: \(String(text.prefix(2_000)))",
            generating: BookFactsGuess.self
        )
        return response.content
    }
}
