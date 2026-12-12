import SwiftUI
import PDFKit
import AVKit

/// PDFs and videos in the detail view (Dec 6 2026; web twin: `showFileView` in timegrid.js).
/// The item's own file opens straight from the folder (`meta.file`): a PDF to page through
/// (PDFKit), a video to play (AVKit). Nothing is copied; the file is read only while it's open.
struct FileItemViewer: View {
    let item: Item
    @Environment(\.appTheme) private var theme

    private enum Phase { case opening, pdf(PDFDocument), video(AVPlayer), missing }
    @State private var phase: Phase = .opening
    @State private var access: FolderSources.FileAccess?

    var body: some View {
        ZStack {
            switch phase {
            case .opening:
                ProgressView().controlSize(.small)
            case .pdf(let doc):
                PDFPages(document: doc)
            case .video(let player):
                VideoPlayer(player: player)
            case .missing:
                Text("This file isn’t in your folders anymore, or Senapso can’t open it.")
                    .font(.karst(size: 14))
                    .foregroundStyle(theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.surfaceRaised)
        .task(id: item.id) { await open() }
        .onDisappear { close() }
    }

    private func open() async {
        close()
        phase = .opening
        guard let a = FolderSources.shared.fileAccess(for: item) else { phase = .missing; return }
        access = a
        let kind = item.kind
        let url = a.url
        // iCloud may still need to bring the file: wait for it off the main thread.
        let ready = await Task.detached(priority: .userInitiated) { FolderSources.waitForDownload(url) }.value
        guard !Task.isCancelled, access?.url == url else { return }
        guard ready else { phase = .missing; return }
        if kind == "pdf" {
            // Opened here: PDFKit reads pages only as they're shown.
            phase = PDFDocument(url: url).map { .pdf($0) } ?? .missing
        } else {
            phase = .video(AVPlayer(url: url))
        }
    }

    private func close() {
        if case .video(let p) = phase { p.pause() }
        access?.stop()
        access = nil
    }
}

/// PDFKit's own view: scroll or swipe through the pages, pinch to zoom, find and select text.
#if os(macOS)
private struct PDFPages: NSViewRepresentable {
    let document: PDFDocument
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.backgroundColor = .clear
        v.document = document
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) { if v.document !== document { v.document = document } }
}
#else
private struct PDFPages: UIViewRepresentable {
    let document: PDFDocument
    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.backgroundColor = .clear
        v.document = document
        return v
    }
    func updateUIView(_ v: PDFView, context: Context) { if v.document !== document { v.document = document } }
}
#endif
