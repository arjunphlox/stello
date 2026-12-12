import UIKit
import SwiftUI
import SwiftData
import UniformTypeIdentifiers

@objc(ShareViewController)
final class ShareViewController: UIViewController {

    private var hostingController: UIHostingController<ShareView>!
    private var context: ModelContext?
    private var saved: [Item] = []
    private var savedURLs: [String] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        embed(phase: .saving)
        Task { await processSharedItems() }
    }

    // MARK: - Embed helper

    private func embed(phase: SharePhase, canvases: [SafariSaveInbox.CanvasEntry] = []) {
        let onDone: (ShareEdits) -> Void = { [weak self] edits in self?.finish(with: edits) }
        let onCanvas: (SafariSaveInbox.CanvasEntry) -> Void = { [weak self] canvas in
            guard let self, !self.savedURLs.isEmpty else { return }
            // The app places them the next time it opens (or at once on the Mac).
            SafariSaveInbox.enqueue(.init(id: UUID().uuidString.lowercased(), at: Date(), canvas: canvas.id,
                                          newName: nil, groupName: nil,
                                          entries: self.savedURLs.map { .init(kind: "link", url: $0) }, from: "share"))
        }
        let onCancel: () -> Void = { [weak self] in
            self?.extensionContext?.cancelRequest(
                withError: NSError(domain: "SenapsoShare", code: 0)
            )
        }
        let view = ShareView(phase: phase, onCancel: onCancel, canvases: canvases, onCanvas: onCanvas, onDone: onDone)
        if hostingController == nil {
            hostingController = UIHostingController(rootView: view)
            addChild(hostingController)
            self.view.addSubview(hostingController.view)
            hostingController.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                hostingController.view.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
                hostingController.view.trailingAnchor.constraint(equalTo: self.view.trailingAnchor),
                hostingController.view.topAnchor.constraint(equalTo: self.view.topAnchor),
                hostingController.view.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
            ])
            hostingController.didMove(toParent: self)
        } else {
            hostingController.rootView = view
        }
    }

    // MARK: - Process shared items

    private func processSharedItems() async {
        guard let extensionCtx = extensionContext else {
            embed(phase: .error("No content to save."))
            return
        }
        let attachments = extensionCtx.inputItems.compactMap { $0 as? NSExtensionItem }.flatMap { $0.attachments ?? [] }
        do {
            let container = try SenapsoStore.makeExtensionContainer()
            let context = ModelContext(container)
            self.context = context
            let inputs = await loadInputs(from: attachments)
            guard !inputs.isEmpty else {
                embed(phase: .error("Could not read shared content."))
                return
            }
            var titles: [String] = []
            for input in inputs {
                switch input {
                case .url(let url):
                    let item = try await CaptureService.captureURL(url, context: context)
                    saved.append(item)
                    savedURLs.append(item.sourceURL ?? url.absoluteString)
                    titles.append(CaptureService.domain(from: url) ?? url.host ?? url.absoluteString)
                case .text(let text):
                    // Text holding links saves each link; other text saves as a note.
                    for part in CaptureService.classify(text: text) {
                        switch part {
                        case .url(let url):
                            let item = try await CaptureService.captureURL(url, context: context)
                            saved.append(item)
                            savedURLs.append(item.sourceURL ?? url.absoluteString)
                            titles.append(CaptureService.domain(from: url) ?? url.absoluteString)
                        case .text(let t):
                            saved.append(try CaptureService.captureText(t, context: context))
                            titles.append(String(t.prefix(60)))
                        case .image(let data):
                            saved.append(try CaptureService.captureImage(data, context: context))
                        }
                    }
                case .image(let data):
                    saved.append(try CaptureService.captureImage(data, context: context))
                }
            }
            // One link shared twice (as a link and in text) is one item.
            var seen = Set<UUID>()
            saved = saved.filter { seen.insert($0.id).inserted }
            guard !saved.isEmpty else {
                embed(phase: .error("Nothing here Senapso can save yet."))
                return
            }
            let folder = writeFiles()
            let summary = saved.count == 1
                ? (titles.first ?? "1 picture")
                : "\(saved.count) items"
            embed(phase: .saved(title: summary, folder: folder),
                  canvases: savedURLs.isEmpty ? [] : SafariSaveInbox.canvases())
        } catch {
            embed(phase: .error(error.localizedDescription))
        }
    }

    /// Writes each saved item's file into the new-saves folder. Returns the folder's name when
    /// every file was written, nil when the app will write them on its next open.
    private func writeFiles() -> String? {
        var allWritten = true
        for item in saved {
            if case .written = ExtensionFolderWrites.write(item) { continue }
            allWritten = false
        }
        return allWritten ? ExtensionFolderWrites.target?.name : nil
    }

    /// Done: a note and tags typed here go onto every saved item, then the files are rewritten.
    private func finish(with edits: ShareEdits) {
        if let context, !edits.isEmpty {
            let note = edits.note.trimmingCharacters(in: .whitespacesAndNewlines)
            for item in saved {
                if !note.isEmpty, !(item.snippets ?? []).contains(where: { $0.text == note }) {
                    let snippet = Snippet(text: note, source: "manual")
                    context.insert(snippet)
                    snippet.item = item
                    item.snippetsChangedAt = .now
                }
                for raw in edits.tags {
                    let name = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
                    guard !name.isEmpty, !item.tags.contains(where: { $0.name.lowercased() == name.lowercased() }) else { continue }
                    item.tags.append(ItemTag(name: name, category: "subject", weight: 0.9, source: "manual"))
                }
                item.updatedAt = .now
            }
            try? context.save()
            _ = writeFiles()
        }
        extensionContext?.completeRequest(returningItems: nil)
    }

    // MARK: - Load inputs

    private enum SharedInput {
        case url(URL)
        case text(String)
        case image(Data)
    }

    /// Every attachment becomes one input: web links, pictures (also picture files), then text.
    private func loadInputs(from attachments: [NSItemProvider]) async -> [SharedInput] {
        var out: [SharedInput] = []
        for provider in attachments.prefix(20) {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
               let data = await loadImageData(provider) {
                out.append(.image(data))
            } else if provider.canLoadObject(ofClass: NSURL.self),
                      let url = try? await loadObject(provider, ofClass: NSURL.self) as URL,
                      url.scheme == "http" || url.scheme == "https" {
                out.append(.url(url))
            } else if provider.canLoadObject(ofClass: NSString.self),
                      let text = try? await loadObject(provider, ofClass: NSString.self) as String {
                out.append(.text(text))
            }
        }
        // Apps that share a link often add its title as text: keep only the link then.
        if out.contains(where: { if case .url = $0 { true } else { false } }) {
            out.removeAll { input in
                guard case .text(let s) = input else { return false }
                return !CaptureService.classify(text: s).contains { if case .url = $0 { true } else { false } }
            }
        }
        return out
    }

    /// Picture bytes as shared (keeps HEIC/JPEG as is); a UIImage only as a last resort.
    private func loadImageData(_ provider: NSItemProvider) async -> Data? {
        let data: Data? = await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
        if let data, UIImage(data: data) != nil { return data }
        if let image = try? await loadObject(provider, ofClass: UIImage.self) { return image.jpegData(compressionQuality: 0.9) }
        return nil
    }

    private func loadObject<T: NSItemProviderReading>(
        _ provider: NSItemProvider,
        ofClass type: T.Type
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadObject(ofClass: type) { object, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let object = object as? T {
                    continuation.resume(returning: object)
                } else {
                    continuation.resume(throwing: NSError(
                        domain: "SenapsoShare", code: 1,
                        userInfo: [NSLocalizedDescriptionKey: "Unexpected shared item type."]
                    ))
                }
            }
        }
    }
}
