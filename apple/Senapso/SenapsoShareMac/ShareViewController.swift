import AppKit
import UniformTypeIdentifiers

/// "Senapso" in the Mac Share menu. Links, text and pictures shared from any app are saved
/// into Senapso.
///
/// The extension never writes the folders or the library itself (on the Mac it can't open the
/// folder the app was given). It leaves one request in the App Group inbox, the same one Safari
/// uses (`SafariSaveInbox`), and tells the app, opening it in the background if it isn't
/// running. The app saves through its normal path, which writes the item file to the folder.
@objc(ShareViewController)
@MainActor
final class ShareViewController: NSViewController {
    private let label = NSTextField(labelWithString: "Saving to Senapso…")

    override func loadView() {
        let box = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 64))
        label.font = .systemFont(ofSize: NSFont.systemFontSize)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: box.leadingAnchor, constant: 20),
        ])
        view = box
        preferredContentSize = box.frame.size
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        Task { await save() }
    }

    private func save() async {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        var entries: [SafariSaveInbox.Entry] = []
        for provider in providers.prefix(20) {
            entries += await Self.entries(from: provider)
        }
        var seen = Set<String>()
        entries = entries.filter { $0.kind != "link" || seen.insert($0.url).inserted }
        guard !entries.isEmpty else { return finish("Nothing here Senapso can save", ok: false) }
        let request = SafariSaveInbox.Request(
            id: UUID().uuidString.lowercased(), at: Date(), canvas: nil, newName: nil, groupName: nil,
            entries: entries, from: "mac-share")
        guard SafariSaveInbox.enqueue(request) else {
            return finish("Senapso can't be reached. Open Senapso once, then try again.", ok: false)
        }
        _ = SafariSaves.tellApp()
        finish(entries.count == 1 ? "Saved to Senapso" : "Saved \(entries.count) to Senapso", ok: true)
    }

    private func finish(_ text: String, ok: Bool) {
        label.stringValue = text
        Task {
            try? await Task.sleep(for: .seconds(ok ? 0.8 : 2.5))
            if ok {
                extensionContext?.completeRequest(returningItems: nil)
            } else {
                extensionContext?.cancelRequest(withError: NSError(domain: "SenapsoShareMac", code: 0))
            }
        }
    }

    /// One shared thing as inbox entries: a file from Finder (picture, or a Markdown or text
    /// note), a web address, picture bytes, or text (its web addresses saved as links).
    private static func entries(from provider: NSItemProvider) async -> [SafariSaveInbox.Entry] {
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
           let url = await loadURL(provider, type: .fileURL), url.isFileURL {
            return fileEntry(url).map { [$0] } ?? []
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let url = await loadURL(provider, type: .url), url.scheme == "http" || url.scheme == "https" {
            return [.init(kind: "link", url: url.absoluteString)]
        }
        if let type = provider.registeredContentTypes.first(where: { $0.conforms(to: .image) }),
           let data = await loadData(provider, type: type),
           let name = SafariSaveInbox.storePicture(data, fileExtension: type.preferredFilenameExtension ?? "png") {
            return [.init(kind: "picture", url: "", file: name)]
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
           let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
            return textEntries(text)
        }
        return []
    }

    private static func loadData(_ provider: NSItemProvider, type: UTType) async -> Data? {
        await withCheckedContinuation { done in
            _ = provider.loadDataRepresentation(for: type) { data, _ in done.resume(returning: data) }
        }
    }

    private static func loadURL(_ provider: NSItemProvider, type: UTType) async -> URL? {
        let item = try? await provider.loadItem(forTypeIdentifier: type.identifier)
        if let url = item as? URL { return url }
        if let data = item as? Data { return URL(dataRepresentation: data, relativeTo: nil) }
        if let s = item as? String { return URL(string: s) }
        return nil
    }

    private static let imageExtensions: Set<String> = ["png", "jpeg", "jpg", "heic", "webp", "gif"]

    private static func fileEntry(_ url: URL) -> SafariSaveInbox.Entry? {
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) {
            guard let data = try? Data(contentsOf: url),
                  let name = SafariSaveInbox.storePicture(data, fileExtension: ext) else { return nil }
            return .init(kind: "picture", url: "", file: name)
        }
        if ext == "md" || ext == "txt", let data = try? Data(contentsOf: url),
           let text = String(data: data, encoding: .utf8), !text.isEmpty {
            return .init(kind: "text", url: "", text: String(text.prefix(5000)))
        }
        return nil
    }

    private static func textEntries(_ text: String) -> [SafariSaveInbox.Entry] {
        let links = (try? NSRegularExpression(pattern: #"https?://[^\s<>"']+"#))
            .map { re in
                re.matches(in: text, range: NSRange(text.startIndex..., in: text))
                    .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            } ?? []
        if !links.isEmpty { return links.map { .init(kind: "link", url: $0) } }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count > 5 ? [.init(kind: "text", url: "", text: String(t.prefix(5000)))] : []
    }
}
