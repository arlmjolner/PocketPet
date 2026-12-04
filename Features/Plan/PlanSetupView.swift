import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import VisionKit
import OrielModel
import OrielDesign
import OrielIntelligence
import OrielActions

/// The questions before a plan: what kind of exam, what it covers (typed or read from a
/// syllabus, notes or slides), past exams, how the person likes to study, time per day,
/// and whether to fit sessions around their calendar. Answers are kept for "Make a new plan".
struct PlanSetupView: View {
    let intention: Intention
    var onDone: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var brief = StudyBrief()
    @State private var target: Target = .material
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showScanner = false
    @State private var showFiles = false
    @State private var reading = 0
    @State private var planning = false
    @FocusState private var topicsFocused: Bool

    enum Target { case material, pastExams }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    header
                    if intention.isExam { formatQuestion }
                    topicsQuestion
                    if intention.isExam { pastExamsQuestion }
                    techniquesQuestion
                    timeQuestion
                    calendarQuestion
                }
                .padding(.horizontal, OrielSpace.margin)
                .padding(.vertical, 16)
            }
            .background(Color.orielWall)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) { footer }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { topicsFocused = false } }
            }
            .onAppear(perform: load)
            .onChange(of: photoItems) { _, items in Task { await addPhotos(items) } }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
                Task { await addFiles(result) }
            }
            .fullScreenCover(isPresented: $showScanner) {
                DocumentScanner { images in Task { await addScans(images) } }.ignoresSafeArea()
            }
        }
    }

    // MARK: Questions

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("A few questions so the plan fits").font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            Text("Let’s plan \(intention.title).").font(.orielHeadline(30))
            if let due = intention.dueDate {
                Text("\(due.formatted(.dateTime.weekday(.wide).day().month(.wide))), \(NextStepEngine.reason(for: due, now: .now, calendar: .current).lowercased())")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            }
        }
    }

    private var formatQuestion: some View {
        question("What kind of exam?") {
            chips(StudyBrief.Format.allCases, selected: { $0 == brief.format }, label: \.label) { brief.format = $0 }
        }
    }

    private var topicsQuestion: some View {
        question(intention.isExam ? "What does it cover?" : "What does it involve?") {
            TextField("Topics or chapters, e.g. kinship, rituals, fieldwork", text: $brief.topics, axis: .vertical)
                .lineLimit(2...6)
                .font(.orielBody)
                .focused($topicsFocused)
                .padding(14)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.orielInk, lineWidth: 1))
            Text("Or add the syllabus, your notes or slides. I read them on this iPhone.")
                .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            addButtons(for: .material)
            materialList(brief.materialNames)
        }
    }

    private var pastExamsQuestion: some View {
        question("Do you have past exams?") {
            HStack(spacing: 10) {
                chip(String(localized: "Yes"), selected: brief.hasPastExams) { brief.hasPastExams = true }
                chip(String(localized: "No"), selected: !brief.hasPastExams) { brief.hasPastExams = false; brief.pastExamText = "" }
            }
            if brief.hasPastExams {
                Text("Add them and I’ll plan timed practice with them. Or just keep them handy.")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                addButtons(for: .pastExams)
                if !brief.pastExamText.isEmpty {
                    Label("Past exams read", systemImage: "checkmark").font(.orielCaption)
                }
            }
        }
    }

    private var techniquesQuestion: some View {
        question("How do you like to study?") {
            chips(StudyBrief.Technique.allCases, selected: { brief.techniques.contains($0) }, label: \.label) { t in
                if let i = brief.techniques.firstIndex(of: t) { brief.techniques.remove(at: i) } else { brief.techniques.append(t) }
            }
            Text("Pick any. I’ll also learn from the steps you finish and the ones you put off.")
                .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
        }
    }

    private var timeQuestion: some View {
        question("How much time a day?") {
            HStack(spacing: 10) {
                ForEach([(30, "30 min"), (60, "1 h"), (90, "1 h 30"), (120, "2 h")], id: \.0) { minutes, text in
                    chip(text, selected: brief.minutesPerDay == minutes) { brief.minutesPerDay = minutes }
                }
            }
        }
    }

    private var calendarQuestion: some View {
        Toggle(isOn: $brief.useCalendar) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Fit sessions around my calendar").font(.orielBodyStrong)
                Text("I look at when you’re busy and plan around it. Nothing is added until you say so.")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            }
        }
        .tint(Color.orielInk)
    }

    // MARK: Pieces

    private func question<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.orielBodyStrong)
            content()
        }
    }

    private func chips<T: Hashable>(_ items: [T], selected: @escaping (T) -> Bool, label: KeyPath<T, String>,
                                    action: @escaping (T) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], alignment: .leading, spacing: 10) {
            ForEach(items, id: \.self) { item in
                chip(item[keyPath: label], selected: selected(item)) { action(item) }
            }
        }
    }

    private func chip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.orielBody)
                .foregroundStyle(selected ? Color.orielWall : Color.orielInk)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(selected ? Color.orielInk : Color.clear))
                .overlay(Capsule().stroke(Color.orielInk, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func addButtons(for target: Target) -> some View {
        HStack(spacing: 10) {
            PhotosPicker(selection: Binding(get: { photoItems }, set: { self.target = target; photoItems = $0 }),
                         maxSelectionCount: 10, matching: .images) {
                CaptureLabel(title: "Photo", systemImage: "camera")
            }
            if VNDocumentCameraViewController.isSupported {
                Button { self.target = target; showScanner = true } label: { CaptureLabel(title: "Scan", systemImage: "doc.viewfinder") }
            }
            Button { self.target = target; showFiles = true } label: { CaptureLabel(title: "File", systemImage: "doc") }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func materialList(_ names: [String]) -> some View {
        if reading > 0 {
            Label("Reading \(reading)…", systemImage: "text.viewfinder").font(.orielCaption)
        }
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(names, id: \.self) { name in
                    Label(name, systemImage: "doc.text").font(.orielCaption).lineLimit(1)
                }
                Button("Remove all") { brief.materialNames = []; brief.materialText = "" }
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button(planning ? String(localized: "Planning…") : String(localized: "Make my plan")) {
                Task { await makePlan() }
            }
            .buttonStyle(.orielPrimary)
            .disabled(planning || reading > 0)
            Text("Takes a few seconds. Everything stays on this iPhone.")
                .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
        }
        .padding(.horizontal, OrielSpace.margin)
        .padding(.vertical, 12)
        .background(Color.orielWall)
    }

    // MARK: Reading material

    private func load() {
        if let saved = intention.brief {
            brief = saved
        } else {
            let memory = MemoryService(context: context)
            brief.techniques = memory.preferredTechniques()
            if let session = memory.typicalSessionMinutes() { brief.minutesPerDay = max(30, min(120, session * 2)) }
            brief.useCalendar = true
        }
    }

    private func append(_ text: String, name: String) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        switch target {
        case .material:
            brief.materialText = MaterialReader.condense(brief.materialText + "\n" + cleaned)
            brief.materialNames.append(name)
        case .pastExams:
            brief.pastExamText = String((brief.pastExamText + "\n" + cleaned).prefix(4_000))
        }
    }

    private func addPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        reading += items.count
        for (index, item) in items.enumerated() {
            if let data = try? await item.loadTransferable(type: Data.self) {
                append(await MaterialReader.text(fromImage: data), name: String(localized: "Photo \(index + 1)"))
            }
            reading -= 1
        }
        photoItems = []
    }

    private func addScans(_ images: [UIImage]) async {
        reading += images.count
        for (index, image) in images.enumerated() {
            if let data = image.jpegData(compressionQuality: 0.8) {
                append(await MaterialReader.text(fromImage: data), name: String(localized: "Scanned page \(index + 1)"))
            }
            reading -= 1
        }
    }

    private func addFiles(_ result: Result<[URL], Error>) async {
        guard case .success(let urls) = result else { return }
        reading += urls.count
        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                let text = url.pathExtension.lowercased() == "pdf"
                    ? await MaterialReader.text(fromPDF: data)
                    : await MaterialReader.text(fromImage: data)
                append(text, name: url.lastPathComponent)
            }
            reading -= 1
        }
    }

    // MARK: Plan

    private func makePlan() async {
        planning = true
        topicsFocused = false
        intention.brief = brief
        MemoryService(context: context).rememberTechniques(brief.techniques)
        var busy: [DateInterval] = []
        if brief.useCalendar {
            let end = intention.dueDate ?? Date.now.addingTimeInterval(14 * 86_400)
            busy = await EventKitReader().busyIntervals(from: .now, to: end)
        }
        await PlanService(context: context).makePlan(for: intention, busy: busy)
        planning = false
        onDone()
        dismiss()
    }
}

extension StudyBrief.Format {
    var label: String {
        switch self {
        case .multipleChoice: String(localized: "Multiple choice")
        case .written: String(localized: "Written answers")
        case .essay: String(localized: "Essay")
        case .oral: String(localized: "Oral")
        case .practical: String(localized: "Practical")
        case .notSure: String(localized: "Not sure")
        }
    }
}

extension StudyBrief.Technique {
    var label: String {
        switch self {
        case .summaries: String(localized: "Summaries")
        case .flashcards: String(localized: "Flashcards")
        case .practiceQuestions: String(localized: "Practice questions")
        case .mindMaps: String(localized: "Mind maps")
        case .explainOutLoud: String(localized: "Explaining out loud")
        case .rereading: String(localized: "Rereading")
        }
    }
}
