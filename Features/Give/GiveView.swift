import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import VisionKit
import OrielModel
import OrielDesign
import OrielIntelligence

/// Give tab (UX spec 3.4). Saves instantly; with AI available the Understand sheet opens,
/// otherwise the item waits in the queue and is read when the window clears.
struct GiveView: View {
    @Environment(\.modelContext) private var context
    @Environment(AIStatus.self) private var ai
    @State private var understanding: GivenItem?
    @State private var draft = GiveService.Draft()
    @State private var photoItem: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var showScanner = false
    @State private var confirmation: String?
    @State private var errorMessage: String?
    @FocusState private var editorFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                editor.padding(.top, 28)
                Text("Or add it").font(.orielBodyStrong).padding(.top, 22)
                captureRow.padding(.top, 8)
                attachmentList
                Text("You can also share from any app: look for Oriel in the share sheet.")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary).padding(.top, 12)
                Button("Give to Oriel", action: give)
                    .buttonStyle(.orielPrimary)
                    .disabled(!draft.canGive)
                    .opacity(draft.canGive ? 1 : 0.4)
                    .padding(.top, 22)
                Label("Read on this iPhone, never uploaded", systemImage: "lock")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                    .frame(maxWidth: .infinity).padding(.top, 10)
            }
            .padding(.horizontal, OrielSpace.margin)
            .padding(.top, 16)
        }
        .background(Color.orielWall)
        .overlay(alignment: .top) { toast }
        .sheet(item: $understanding) { item in UnderstandView(item: item) }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { editorFocused = false }
            }
        }
        .onChange(of: photoItem) { _, item in Task { await addPhoto(item) } }
        .fileImporter(isPresented: $showFileImporter,
                      allowedContentTypes: [.pdf, .image, .plainText]) { result in
            addFile(result)
        }
        .fullScreenCover(isPresented: $showScanner) {
            DocumentScanner { images in addScans(images) }.ignoresSafeArea()
        }
        .alert("Couldn’t save this", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK") { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    // MARK: Pieces

    private var header: some View {
        HStack(alignment: .bottom, spacing: 16) {
            OrielWindow(sky: .current(), width: 56) {
                CompanionView(mood: .idle).frame(width: 20, height: 18)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("I’ll work out what it is")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                Text("Give me anything.").font(.orielHeadline(32))
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Write it down").font(.orielBodyStrong)
            TextField("Essay on social capital, 2,000 words, due the 18th…",
                      text: $draft.text, axis: .vertical)
                .lineLimit(4...8)
                .font(.orielBody)
                .focused($editorFocused)
                .padding(.horizontal, 16).padding(.vertical, 14)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orielInk, lineWidth: 1))
        }
    }

    private var captureRow: some View {
        // At accessibility text sizes the four buttons stack instead of squeezing.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                                         : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            PhotosPicker(selection: $photoItem, matching: .images) {
                CaptureLabel(title: "Photo", systemImage: "camera")
            }
            if VNDocumentCameraViewController.isSupported {
                Button { showScanner = true } label: {
                    CaptureLabel(title: "Scan", systemImage: "doc.viewfinder")
                }
            }
            Button { showFileImporter = true } label: {
                CaptureLabel(title: "File", systemImage: "doc")
            }
            PasteButton(payloadType: String.self) { strings in
                draft.text += (draft.text.isEmpty ? "" : "\n") + strings.joined(separator: "\n")
            }
            .labelStyle(.titleAndIcon)
            .buttonBorderShape(.roundedRectangle(radius: 16))
            .tint(.orielInk)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var attachmentList: some View {
        if !draft.attachments.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(draft.attachments.enumerated()), id: \.offset) { index, file in
                    HStack {
                        Image(systemName: file.kind == .pdf ? "doc.richtext" : "photo")
                        Text(file.fileName).font(.orielCaption).lineLimit(1)
                        Spacer()
                        Button { draft.attachments.remove(at: index) } label: {
                            Image(systemName: "xmark").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Remove \(file.fileName)")
                    }
                }
            }
            .padding(.top, 12)
        }
    }

    @ViewBuilder private var toast: some View {
        if let confirmation {
            Text(confirmation)
                .font(.orielCaption)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Capsule().fill(Color.orielWall))
                .overlay(Capsule().stroke(Color.orielInk, lineWidth: 1))
                .transition(.move(edge: .top).combined(with: .opacity))
                .padding(.top, 8)
                .accessibilityAddTraits(.isStaticText)
        }
    }

    // MARK: Actions

    private func give() {
        do {
            editorFocused = false
            let item = try GiveService(context: context).give(draft)
            draft = GiveService.Draft()
            if ai.state.isAvailable {
                understanding = item
                return
            }
            withAnimation { confirmation = String(localized: "Saved. I’ll read it once the window clears.") }
            Task {
                try? await Task.sleep(for: .seconds(2.5))
                withAnimation { confirmation = nil }
            }
        } catch {
            errorMessage = String(localized: "Please try again.")
        }
    }

    private func addPhoto(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
        draft.attachments.append((kind: .image, fileName: "Photo.jpg", data: data))
        if draft.source == .typed { draft.source = .photo }
        photoItem = nil
    }

    private func addFile(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        let kind: AttachmentKind = url.pathExtension.lowercased() == "pdf" ? .pdf : .image
        draft.attachments.append((kind: kind, fileName: url.lastPathComponent, data: data))
        if draft.source == .typed { draft.source = .file }
    }

    private func addScans(_ images: [UIImage]) {
        for (index, image) in images.enumerated() {
            guard let data = image.jpegData(compressionQuality: 0.8) else { continue }
            draft.attachments.append((kind: .image, fileName: "Scan \(index + 1).jpg", data: data))
        }
        if draft.source == .typed { draft.source = .scan }
    }
}

/// Outlined square capture button (Photo, Scan, File).
private struct CaptureLabel: View {
    let title: LocalizedStringKey
    let systemImage: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage).font(.system(size: 20, weight: .light))
            Text(title).font(.orielCaption.weight(.semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 72)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orielInk, lineWidth: 1))
        .contentShape(Rectangle())
    }
}

/// VisionKit document camera.
private struct DocumentScanner: UIViewControllerRepresentable {
    let onFinish: ([UIImage]) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScanner
        init(_ parent: DocumentScanner) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            parent.onFinish((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
            parent.dismiss()
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.dismiss()
        }
    }
}

#Preview {
    GiveView().modelContainer(try! OrielStore.makeContainer(.inMemory))
}
