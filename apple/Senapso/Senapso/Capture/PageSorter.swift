import Foundation
import JavaScriptCore
import os

/// What the page readers made of a saved link: kind, typed metadata, images.
///
/// The readers are the same JavaScript the web uses (`src/lib/readers/`, bundled into
/// `senapso-engine.js` by `npm run build:engine`), run on the device in Apple's JavaScript
/// engine, so a link sorts the same here, in the Chrome extension and on the web. Rules
/// only, no AI. The answer's metadata is already in the JSON shape the meta structs encode
/// to, so it goes straight into `item.metadataJSON`.
nonisolated struct PageRead: Sendable {
    var kind: ItemKind
    var title: String?
    var summary: String?
    var extractedText: String?
    var domain: String?
    var isGone: Bool
    /// Ready for `item.metadataJSON`; nil for a plain link.
    var metadataJSON: String?
    /// Cover first (product gallery / post media / music cover / og:image).
    var imageURLs: [URL]
    /// "product", "post" or "og".
    var imageSource: String
    /// Tried in order when `imageURLs` all fail (og:image behind a gallery, book covers).
    var fallbackImageURLs: [URL]
    var confidence: Double

    func meta<T: Decodable>(_ type: T.Type) -> T? {
        guard let metadataJSON else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(metadataJSON.utf8))
    }

    /// Parses one reader answer (the `/api/classify` shape); nil for an error answer.
    init?(json: [String: Any]) {
        guard json["error"] == nil,
              let raw = json["kind"] as? String,
              let kind = ItemKind(rawValue: raw) else { return nil }
        self.kind = kind
        title = Self.text(json["title"])
        summary = Self.text(json["summary"])
        extractedText = Self.text(json["extractedText"])
        domain = Self.text(json["domain"])
        isGone = (json["status"] as? String) == "gone"
        if let meta = json["metadata"], !(meta is NSNull),
           JSONSerialization.isValidJSONObject(meta),
           let data = try? JSONSerialization.data(withJSONObject: meta, options: [.sortedKeys]) {
            metadataJSON = String(decoding: data, as: UTF8.self)
        } else {
            metadataJSON = nil
        }
        let images = json["images"] as? [String: Any] ?? [:]
        imageURLs = Self.urls(images["urls"])
        imageSource = images["source"] as? String ?? "og"
        fallbackImageURLs = Self.urls(images["fallbacks"])
        confidence = (json["confidence"] as? NSNumber)?.doubleValue ?? 0
    }

    private static func text(_ value: Any?) -> String? {
        guard let s = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    private static func urls(_ value: Any?) -> [URL] {
        (value as? [String] ?? []).compactMap { URL(string: $0) }
    }
}

/// Sorts saved links into kinds on the device. The app fetches the page itself (device IP,
/// so bot walls behave as before) and hands the HTML to the readers; the per-kind lookups
/// (GitHub, Shopify `.json`, X, Open Library, music) are fetched by the app too. Needs no
/// account and works offline (the URL and labels decide when the page can't be read).
nonisolated enum PageSorter {
    /// A link waiting for the readers: imports, web saves the web couldn't type, and saves
    /// made before sorting ran on the device. `WebLibraryImporter.readPages` sorts them (kind
    /// only; fields come with Enrich).
    static let unsortedStatus = "awaiting_classify"

    /// True when the readers ship in this bundle (the app and the share extension).
    static var canSort: Bool { SorterEngine.scriptURL != nil }

    /// HTML beyond this is never read (the readers cut at 2 MB too).
    static let maxHTMLBytes = 2_000_000

    /// Kinds Enrich reads an item as again (the readers' `READ_AS_KINDS`).
    static let readAsKinds: Set<ItemKind> = [.post, .product, .resource, .book, .tool, .course, .article, .music]

    /// Kinds a plain link may become on Enrich or a later sort.
    static let linkKinds: Set<ItemKind> = [.post, .product, .resource, .book, .tool, .course, .article, .music]

    /// The `asKind` for an item of `kind`, or nil to classify from scratch.
    static func asKind(for kind: String) -> String? {
        guard let k = ItemKind(rawValue: kind), readAsKinds.contains(k) else { return nil }
        return k.rawValue
    }

    /// Reads one page. `page == nil` means the app couldn't fetch it: the URL and labels
    /// decide, and the page is not fetched again. `kindOnly` skips the field readers (the
    /// import only needs the kind). Nil only when the readers couldn't run.
    static func read(
        url: URL,
        page: PageFetchResult?,
        labels: [String] = [],
        asKind: String? = nil,
        kindOnly: Bool = false
    ) async -> PageRead? {
        var body: [String: Any] = ["url": url.absoluteString, "html": ""]
        if let page {
            body["html"] = String(decoding: page.html.utf8.prefix(maxHTMLBytes), as: UTF8.self)
            if let status = page.statusCode { body["status"] = status }
            if let finalURL = page.finalURL { body["finalURL"] = finalURL.absoluteString }
        }
        if !labels.isEmpty { body["collectionLabels"] = labels }
        if let asKind { body["asKind"] = asKind }
        if kindOnly { body["kindOnly"] = true }
        guard let data = try? JSONSerialization.data(withJSONObject: body),
              let answer = await SorterEngine.shared.run(String(decoding: data, as: UTF8.self)),
              let json = try? JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any]
        else { return nil }
        return PageRead(json: json)
    }
}

/// One JavaScriptCore context running `senapso-engine.js`, made on first use. Every call
/// into it happens on one serial queue, so the context is never used from two threads;
/// pages waiting on a lookup don't block others (the readers are async).
nonisolated final class SorterEngine: @unchecked Sendable {
    static let shared = SorterEngine()

    static var scriptURL: URL? {
        Bundle(for: SorterEngine.self).url(forResource: "senapso-engine", withExtension: "js")
    }

    private static let log = Logger(subsystem: "com.arjunphlox.Senapso", category: "Sorter")
    private let queue = DispatchQueue(label: "com.arjunphlox.Senapso.sorter", qos: .utility)
    private var context: JSContext?
    private var entry: JSValue?
    private var loadFailed = false
    /// Lookups the readers ask for (GitHub, Shopify, X, Open Library, music).
    let session: URLSession = .shared

    /// Runs `SenapsoEngine.readJSON` on one page body; the answer JSON, or nil on an error.
    func run(_ inputJSON: String) async -> String? {
        await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            queue.async {
                let once = Once(cont)
                guard let fn = self.load(), let context = self.context else { once.resume(nil); return }
                let done: @convention(block) (JSValue?, JSValue?) -> Void = { answer, error in
                    if let answer, answer.isString { once.resume(answer.toString()); return }
                    if let error, error.isString { Self.log.debug("read failed: \(error.toString() ?? "", privacy: .public)") }
                    once.resume(nil)
                }
                fn.call(withArguments: [inputJSON, unsafeBitCast(done, to: AnyObject.self)])
                if let exception = context.exception {
                    Self.log.error("reader threw: \(exception.toString() ?? "", privacy: .public)")
                    context.exception = nil
                    once.resume(nil)
                }
            }
        }
    }

    /// Loads the engine once (on `queue`). A missing or broken script leaves every read nil.
    private func load() -> JSValue? {
        if let entry { return entry }
        if loadFailed { return nil }
        guard let url = Self.scriptURL,
              let script = try? String(contentsOf: url, encoding: .utf8),
              let context = JSContext() else {
            loadFailed = true
            Self.log.error("senapso-engine.js missing from the bundle")
            return nil
        }
        context.name = "Senapso sorter"
        let get: @convention(block) (String, Double, String, JSValue) -> Void = { [weak self] url, timeout, headers, callback in
            self?.fetch(url: url, timeoutMs: timeout, headersJSON: headers, callback: callback)
        }
        context.setObject(unsafeBitCast(get, to: AnyObject.self), forKeyedSubscript: "__senapsoNativeGet" as NSString)
        context.evaluateScript(script, withSourceURL: url)
        let fn = context.objectForKeyedSubscript("SenapsoEngine")?.objectForKeyedSubscript("readJSON")
        guard context.exception == nil, let fn, fn.isObject else {
            Self.log.error("senapso-engine.js failed to load: \(context.exception?.toString() ?? "no SenapsoEngine", privacy: .public)")
            loadFailed = true
            return nil
        }
        self.context = context
        entry = fn
        return fn
    }

    /// The readers' network: one GET, answered on `queue` as (status, text, finalURL), or
    /// (null) when it fails. Text is decoded the way `makeNet` decodes it (UTF-8, a cut
    /// multi-byte character dropped, else Windows-1252).
    private func fetch(url: String, timeoutMs: Double, headersJSON: String, callback: JSValue) {
        guard let target = URL(string: url), let scheme = target.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            callback.call(withArguments: [NSNull()])
            return
        }
        var request = URLRequest(url: target)
        request.timeoutInterval = max(1, timeoutMs / 1000)
        if let headers = (try? JSONSerialization.jsonObject(with: Data(headersJSON.utf8))) as? [String: String] {
            for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        }
        let box = CallbackBox(callback)
        let finished = request
        Task.detached(priority: .utility) { [session, queue] in
            let result = try? await session.data(for: finished)
            queue.async {
                guard let (data, response) = result, let http = response as? HTTPURLResponse else {
                    box.value.call(withArguments: [NSNull()])
                    return
                }
                let text = Self.decode(data.prefix(PageSorter.maxHTMLBytes))
                box.value.call(withArguments: [http.statusCode, text, (http.url ?? target).absoluteString])
            }
        }
    }

    static func decode(_ data: Data) -> String {
        let bytes = [UInt8](data)
        for cut in 0...min(3, max(0, bytes.count - 1)) {
            if let s = String(validating: bytes[..<(bytes.count - cut)], as: UTF8.self) { return s }
        }
        return String(data: data, encoding: .windowsCP1252) ?? String(data: data, encoding: .isoLatin1) ?? ""
    }

    /// Resumes a continuation exactly once (the readers answer once; an exception may follow).
    private final class Once: @unchecked Sendable {
        private var cont: CheckedContinuation<String?, Never>?
        init(_ cont: CheckedContinuation<String?, Never>) { self.cont = cont }
        func resume(_ value: String?) {
            cont?.resume(returning: value)
            cont = nil
        }
    }

    private final class CallbackBox: @unchecked Sendable {
        let value: JSValue
        init(_ value: JSValue) { self.value = value }
    }
}
