import SwiftUI
import SwiftData
import FoundationModels
import OrielModel
import OrielDesign
import OrielIntelligence
import OrielActions

/// Understand screen (UX spec 3.5): fields fill in as the model reads, then the user
/// checks them, then goes on to Confirm, which is the only place anything is written.
struct UnderstandView: View {
    let item: GivenItem

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var partial: ItemReading.PartiallyGenerated?
    @State private var intention: Intention?
    @State private var phase: Phase = .reading
    @State private var editing: String?
    @State private var confirming = false

    enum Phase: Equatable { case reading, ready, keptAsNote, failed }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    switch phase {
                    case .reading, .ready:
                        fieldRows.padding(.top, 28)
                        if !suggestions.isEmpty { actionList.padding(.top, 28) }
                    case .keptAsNote:
                        message("I kept this as a note. You’ll find it in Find.")
                    case .failed:
                        message("I couldn’t read this one. It’s saved, and I’ll try again later.")
                    }
                }
                .padding(.horizontal, OrielSpace.margin)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Color.orielWall)
            .safeAreaInset(edge: .bottom) { footer }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .navigationDestination(isPresented: $confirming) {
                if let intention { ConfirmView(intention: intention) { dismiss() } }
            }
        }
        .task { await read() }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .bottom, spacing: 16) {
            OrielWindow(sky: .current(), width: 72) {
                CompanionView(mood: phase == .reading ? .thinking : .idle)
                    .frame(width: 26, height: 22)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(phase == .reading ? "Reading it now" : "Here’s what I understood")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                Text(headline).font(.orielHeadline(28))
                    .contentTransition(.opacity)
                    .animation(.default, value: headline)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var headline: String {
        guard let kind = intention?.kind.rawValue ?? partial?.kind?.rawValue else { return String(localized: "One moment…") }
        return switch kind {
        case "assignment": String(localized: "This looks like an assignment.")
        case "event": String(localized: "This looks like an event.")
        case "deadline": String(localized: "This looks like a deadline.")
        case "bill": String(localized: "This looks like a bill.")
        case "idea": String(localized: "This looks like an idea.")
        default: String(localized: "This looks like a note.")
        }
    }

    // MARK: Fields (ruled rows, not cards)

    private struct Row: Identifiable {
        let id: String
        let label: LocalizedStringKey
        let value: String?
    }

    private var rows: [Row] {
        if let intention {
            return [
                Row(id: "title", label: "What", value: intention.title),
                Row(id: "date", label: "When", value: intention.dueDate?.formatted(date: .abbreviated, time: .shortened)),
                Row(id: "length", label: "Length", value: intention.fields["length"]),
                Row(id: "amount", label: "Amount", value: intention.fields["amount"])
            ].filter { $0.value?.isEmpty == false || $0.id == "title" || $0.id == "date" }
        }
        // While streaming: show what has arrived; nil values draw as a placeholder line.
        return [
            Row(id: "title", label: "What", value: partial?.title),
            Row(id: "date", label: "When", value: partial?.date.flatMap { $0.isEmpty ? nil : $0 }),
            Row(id: "length", label: "Length", value: partial?.length.flatMap { $0.isEmpty ? nil : $0 })
        ]
    }

    private var fieldRows: some View {
        VStack(spacing: 0) {
            GroupRule()
            ForEach(rows) { row in
                fieldRow(row)
                if row.id != rows.last?.id { Divider().overlay(Color.orielRule) }
            }
            GroupRule()
        }
    }

    private func fieldRow(_ row: Row) -> some View {
        let unsure = intention?.unsureFields.contains(row.id) ?? false
        return Button {
            if phase == .ready { editing = row.id }
        } label: {
            HStack(alignment: .firstTextBaseline) {
                Text(row.label).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                    .frame(width: 72, alignment: .leading)
                if let value = row.value {
                    Text(value).font(.orielBody).foregroundStyle(Color.orielInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if phase != .reading {
                    // Reading finished and there's nothing here: say so, don't look like loading.
                    Text(row.id == "date" ? "No date. Tap to add one" : "Tap to add")
                        .font(.orielBody).foregroundStyle(Color.orielInkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Capsule().fill(Color.orielRule).frame(height: 10).frame(maxWidth: 160)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("Still reading")
                }
                if unsure && row.value != nil {
                    Text("Check")
                        .font(.orielCaption)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .overlay(Capsule().stroke(Color.orielInk, lineWidth: 1))
                }
            }
            .padding(.vertical, OrielSpace.row + 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(phase != .ready)
        .accessibilityHint(phase == .ready ? Text("Edit") : Text(""))
        .sheet(isPresented: Binding(get: { editing == row.id }, set: { if !$0 { editing = nil } })) {
            if let intention { FieldEditor(intention: intention, field: row.id) }
        }
    }

    // MARK: What I'd do

    private var suggestions: [SuggestedActionRecord] { intention?.suggestions ?? [] }

    private var actionList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What I’d do").font(.orielBodyStrong)
            ForEach(suggestions) { suggestion in
                Toggle(isOn: Binding(
                    get: { suggestion.selected },
                    set: { newValue in toggle(suggestion, to: newValue) }
                )) {
                    Text(suggestion.label).font(.orielBody)
                }
                .toggleStyle(CheckToggleStyle())
            }
        }
    }

    private func toggle(_ suggestion: SuggestedActionRecord, to value: Bool) {
        guard let intention else { return }
        var all = intention.suggestions
        if let i = all.firstIndex(where: { $0.id == suggestion.id }) { all[i].selected = value }
        intention.suggestions = all
        try? context.save()
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        VStack(spacing: 10) {
            switch phase {
            case .reading:
                Button("Reading…") {}.buttonStyle(.orielPrimary).disabled(true).opacity(0.4)
            case .ready:
                let count = suggestions.filter(\.selected).count
                Button(count == 0 ? String(localized: "Save") : String(localized: "Review \(count) actions")) {
                    try? context.save()
                    if count == 0 { dismiss() } else { confirming = true }
                }
                .buttonStyle(.orielPrimary)
                Button("Something’s wrong? Fix it") { editing = "title" }
                    .font(.orielCaption).foregroundStyle(Color.orielInk)
            case .keptAsNote, .failed:
                Button("Done") { dismiss() }.buttonStyle(.orielPrimary)
            }
        }
        .padding(.horizontal, OrielSpace.margin)
        .padding(.vertical, 12)
        .background(Color.orielWall)
    }

    private func message(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.orielBody).padding(.top, 28)
    }

    // MARK: Reading

    private func read() async {
        guard phase == .reading else { return }
        let service = UnderstandingService(context: context)
        do {
            intention = try await service.understand(item) { snapshot in
                withAnimation(.easeOut(duration: 0.2)) { partial = snapshot }
            }
            phase = .ready
        } catch {
            phase = item.status == .note ? .keptAsNote : .failed
        }
    }
}

/// Square check, black line, no fill colour (UX spec 5, components).
private struct CheckToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20))
                    .foregroundStyle(Color.orielInk)
                configuration.label.foregroundStyle(Color.orielInk)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// Edits one field. Editing clears its "Check" tag.
private struct FieldEditor: View {
    @Bindable var intention: Intention
    let field: String
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            Form {
                if field == "date" {
                    DatePicker("When", selection: $date)
                } else {
                    TextField("Value", text: $text, axis: .vertical)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
        .presentationDetents([.medium])
        .onAppear(perform: load)
    }

    private var title: LocalizedStringKey {
        switch field {
        case "date": "When"
        case "length": "Length"
        case "amount": "Amount"
        default: "What"
        }
    }

    private func load() {
        switch field {
        case "date": date = intention.dueDate ?? .now
        case "title": text = intention.title
        default: text = intention.fields[field] ?? ""
        }
    }

    private func save() {
        switch field {
        case "date": intention.dueDate = date
        case "title": intention.title = text
        default:
            var fields = intention.fields
            fields[field] = text.isEmpty ? nil : text
            intention.fields = fields
        }
        intention.unsureFields.remove(field)
        intention.updatedAt = .now
        dismiss()
    }
}
