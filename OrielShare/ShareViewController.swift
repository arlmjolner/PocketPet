import UIKit
import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import OrielModel
import OrielDesign

/// Share extension (architecture spec, section 7): save to the shared store and leave.
/// The extension never runs the model; the app reads the item on its next activation.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let host = UIHostingController(rootView: ShareSheet(items: items) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        } onCancel: { [weak self] in
            self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
        })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}

private struct ShareSheet: View {
    let items: [NSExtensionItem]
    let onDone: () -> Void
    let onCancel: () -> Void

    @State private var note = ""
    @State private var preview = ""
    @State private var attachments: [(kind: AttachmentKind, fileName: String, data: Data)] = []
    @State private var saving = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom, spacing: 14) {
                    OrielWindow(sky: .current(), width: 48) {
                        CompanionView(mood: .idle).frame(width: 18, height: 15)
                    }
                    Text("Give this to Oriel").font(.orielHeadline(26))
                }
                if !preview.isEmpty {
                    Text(preview).font(.orielBody).lineLimit(4)
                        .foregroundStyle(Color.orielInkSecondary)
                }
                TextField("Add a note (optional)", text: $note, axis: .vertical)
                    .lineLimit(2...4)
                    .padding(12)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.orielInk, lineWidth: 1))
                Spacer()
                Button(saving ? "Saving…" : "Give", action: save)
                    .buttonStyle(.orielPrimary)
                    .disabled(saving)
            }
            .padding(OrielSpace.margin)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
            }
        }
        .task { await load() }
    }

    private func load() async {
        for provider in items.flatMap({ $0.attachments ?? [] }) {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
               let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL,
               !url.isFileURL {
                preview += (preview.isEmpty ? "" : "\n") + url.absoluteString
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
                      let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                preview += (preview.isEmpty ? "" : "\n") + text
            } else if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier),
                      let data = try? await loadData(provider, type: .pdf) {
                attachments.append((kind: .pdf, fileName: provider.suggestedName ?? "Document.pdf", data: data))
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
                      let data = try? await loadData(provider, type: .image) {
                attachments.append((kind: .image, fileName: provider.suggestedName ?? "Image.jpg", data: data))
            }
        }
        if preview.isEmpty, let first = attachments.first { preview = first.fileName }
    }

    private func loadData(_ provider: NSItemProvider, type: UTType) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            _ = provider.loadDataRepresentation(for: type) { data, error in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown)) }
            }
        }
    }

    @MainActor
    private func save() {
        saving = true
        do {
            let container = try OrielStore.makeContainer(.extension)
            let text = [note, preview].filter { !$0.isEmpty }.joined(separator: "\n\n")
            try GiveService(context: container.mainContext)
                .give(.init(text: text, source: .share, attachments: attachments))
            onDone()
        } catch {
            saving = false
        }
    }
}
