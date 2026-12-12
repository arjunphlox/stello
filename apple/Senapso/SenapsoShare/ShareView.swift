import SwiftUI

enum SharePhase {
    case saving
    /// folder: the folder the files went into; nil when the app writes them on its next open.
    case saved(title: String?, folder: String?)
    case error(String)
}

/// What the person typed after saving: added to every saved item on Done.
struct ShareEdits {
    var note: String = ""
    var tagsText: String = ""
    var tags: [String] { tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
    var isEmpty: Bool { note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && tags.isEmpty }
}

struct ShareView: View {
    let phase: SharePhase
    let onCancel: () -> Void
    /// Canvases to offer after web links are saved.
    var canvases: [SafariSaveInbox.CanvasEntry] = []
    var onCanvas: ((SafariSaveInbox.CanvasEntry) -> Void)? = nil
    var onDone: ((ShareEdits) -> Void)? = nil
    @State private var picked: String?
    @State private var edits = ShareEdits()
    /// Any tap or typing keeps the sheet open; untouched, it closes on its own.
    @State private var touched = false
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.clear
                .background(.regularMaterial)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                switch phase {
                case .saving:
                    ProgressView()
                        .scaleEffect(1.4)
                    Text("Saving to Senapso…")
                        .font(.headline.weight(.medium))

                case .saved(let title, let folder):
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.green)
                    Text("Saved")
                        .font(.headline.weight(.medium))
                    if let title {
                        Text(title)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                    }
                    Text(folder.map { "In your \($0) folder" } ?? "Goes into your folder when Senapso opens")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    editFields
                    if !canvases.isEmpty {
                        canvasRow
                    }
                    Button("Done") { onDone?(edits) }
                        .buttonStyle(.bordered)
                        .frame(minHeight: 44)
                    if !touched, canvases.isEmpty {
                        Text("Closes in a moment. Tap to add a note or tags.")
                            .font(.footnote)
                            .foregroundStyle(.tertiary)
                    }

                case .error(let message):
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.orange)
                    Text("Couldn't Save")
                        .font(.headline.weight(.medium))
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Cancel", action: onCancel)
                        .buttonStyle(.bordered)
                }
            }
            .padding(32)
            .frame(maxWidth: 480)
        }
        .simultaneousGesture(TapGesture().onEnded { touched = true })
        .onChange(of: focused) { _, isFocused in if isFocused { touched = true } }
        .onChange(of: edits.note) { touched = true }
        .onChange(of: edits.tagsText) { touched = true }
        .task(id: phaseKey) {
            // With canvases to pick from, it waits for a tap or Done (as before).
            guard phaseKey == "saved", canvases.isEmpty else { return }
            try? await Task.sleep(for: .seconds(3))
            if !touched { onDone?(edits) }
        }
    }

    private var phaseKey: String {
        switch phase {
        case .saving: "saving"
        case .saved: "saved"
        case .error: "error"
        }
    }

    /// A note and tags for what was just saved.
    private var editFields: some View {
        VStack(spacing: 8) {
            TextField("Add a note", text: $edits.note, axis: .vertical)
                .lineLimit(1...4)
                .focused($focused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            TextField("Tags, separated by commas", text: $edits.tagsText)
                .textInputAutocapitalization(.never)
                .focused($focused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
        }
        .font(.subheadline)
        .padding(.top, 4)
    }

    /// "Add to a canvas": one tap puts the saved links on that canvas too.
    private var canvasRow: some View {
        VStack(spacing: 12) {
            Text(picked.map { "Added to \($0)" } ?? "Add to a canvas")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(canvases, id: \.id) { canvas in
                        Button {
                            guard picked == nil else { return }
                            touched = true
                            picked = canvas.name
                            onCanvas?(canvas)
                        } label: {
                            Text(canvas.name)
                                .font(.subheadline)
                                .lineLimit(1)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(picked == canvas.name ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.07),
                                            in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
            }
        }
    }
}
