import SwiftUI
import SwiftData
import WidgetKit
import OrielModel
import OrielDesign
import OrielIntelligence
import OrielActions

/// One thing, opened from Find: what it is, its plan, what was added outside Oriel
/// (with undo), and the original words.
struct IntentionDetailView: View {
    @Bindable var intention: Intention

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(FocusController.self) private var focus
    @State private var planning = false
    @State private var editingTitle = false
    @State private var editingDate = false
    @State private var confirmDelete = false
    @State private var confirming = false
    @State private var showSetup = false
    @State private var sessionsMessage: String?

    private var steps: [Step] { (intention.steps ?? []).sorted { $0.order < $1.order } }
    private var actions: [ActionRecord] { (intention.actions ?? []).filter { !$0.undone }.sorted { $0.createdAt < $1.createdAt } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                details.padding(.top, 24)
                plan.padding(.top, 32)
                if !actions.isEmpty { added.padding(.top, 32) }
                if let text = intention.givenItem?.text, !text.isEmpty { original(text).padding(.top, 32) }
                Button("Delete", role: .destructive) { confirmDelete = true }
                    .font(.orielBodyStrong)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.top, 32)
                    // Attached to the button so the question appears next to it, not over the title.
                    .confirmationDialog("Delete this?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete", role: .destructive, action: delete)
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Its plan goes too. Things already added to Calendar or Reminders stay there.")
                    }
            }
            .padding(.horizontal, OrielSpace.margin)
            .padding(.bottom, 32)
        }
        .background(Color.orielWall)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(intention.archived ? "Restore" : "Archive") {
                    intention.archived.toggle()
                    save()
                    if intention.archived { dismiss() }
                }
            }
        }
        .navigationDestination(isPresented: $confirming) {
            ConfirmView(intention: intention) { confirming = false }
        }
        .alert("Rename", isPresented: $editingTitle) {
            TextField("Title", text: $intention.title)
            Button("Done") { save() }
        }
        .sheet(isPresented: $editingDate) { dateSheet }
        .sheet(isPresented: $showSetup) { PlanSetupView(intention: intention) }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .bottom, spacing: 16) {
            OrielWindow(sky: .current(), width: 72) {
                CompanionView(mood: .idle).frame(width: 26, height: 22)
            }
            .overlay(alignment: .bottom) {
                if !steps.isEmpty {
                    GeometryReader { geo in
                        Rectangle().fill(Color.orielInk).frame(width: geo.size.width * intention.progress, height: 2)
                    }
                    .frame(width: 72, height: 2).offset(y: 8)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(kindName).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                Button { editingTitle = true } label: {
                    Text(intention.title).font(.orielHeadline(30)).foregroundStyle(Color.orielInk)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Rename")
            }
        }
    }

    private var kindName: String {
        switch intention.kind {
        case .assignment: String(localized: "Assignment")
        case .event: String(localized: "Event")
        case .deadline: String(localized: "Deadline")
        case .bill: String(localized: "Bill")
        case .idea: String(localized: "Idea")
        case .note: String(localized: "Note")
        }
    }

    // MARK: Details

    private var details: some View {
        VStack(spacing: 0) {
            GroupRule()
            Button { editingDate = true } label: {
                row("When", intention.dueDate.map { $0.formatted(date: .complete, time: isDateOnly($0) ? .omitted : .shortened) }
                    ?? String(localized: "No date. Tap to add one"), muted: intention.dueDate == nil)
            }
            .buttonStyle(.plain)
            ForEach(intention.fields.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                Divider().overlay(Color.orielRule)
                row(key == "amount" ? "Amount" : key == "length" ? "Length" : LocalizedStringKey(key.capitalized), value)
            }
            GroupRule()
        }
    }

    private func row(_ label: LocalizedStringKey, _ value: String, muted: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(.orielCaption).foregroundStyle(Color.orielInkSecondary).frame(width: 72, alignment: .leading)
            Text(value).font(.orielBody).foregroundStyle(muted ? Color.orielInkSecondary : Color.orielInk)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, OrielSpace.row + 2)
        .contentShape(Rectangle())
    }

    private func isDateOnly(_ date: Date) -> Bool {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return c.hour == 23 && c.minute == 59
    }

    private var dateSheet: some View {
        NavigationStack {
            Form {
                DatePicker("When", selection: Binding(
                    get: { intention.dueDate ?? .now },
                    set: { intention.dueDate = $0 }))
                if intention.dueDate != nil {
                    Button("Remove date", role: .destructive) { intention.dueDate = nil; editingDate = false; save() }
                }
            }
            .navigationTitle("When").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { editingDate = false; save() } } }
        }
        .presentationDetents([.medium])
    }

    // MARK: Plan

    private var plan: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Plan").font(.orielBodyStrong)
                Spacer()
                if !steps.isEmpty {
                    Text("\(steps.filter { $0.doneAt != nil }.count) of \(steps.count) done")
                        .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                }
            }
            .padding(.bottom, 10)
            if steps.isEmpty {
                Text("No steps yet.").font(.orielBody).foregroundStyle(Color.orielInkSecondary)
                Button(planning ? String(localized: "Planning…") : String(localized: "Make a plan")) { makePlan() }
                .buttonStyle(.orielPrimary).disabled(planning).padding(.top, 14)
                if !intention.suggestions.isEmpty {
                    Button("Add to Calendar or Reminders") { confirming = true }
                        .font(.orielBodyStrong).foregroundStyle(Color.orielInk)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            } else {
                GroupRule()
                ForEach(steps) { step in
                    HStack(spacing: 12) {
                        Button {
                            step.doneAt = step.doneAt == nil ? .now : nil
                            save()
                        } label: {
                            Image(systemName: step.doneAt == nil ? "square" : "checkmark.square.fill")
                                .font(.system(size: 20)).foregroundStyle(Color.orielInk)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(step.doneAt == nil ? Text("Mark done") : Text("Mark not done"))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title).font(.orielBody)
                                .strikethrough(step.doneAt != nil)
                                .foregroundStyle(step.doneAt == nil ? Color.orielInk : Color.orielInkSecondary)
                            Text(stepMeta(step)).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                        }
                        Spacer()
                        if step.doneAt == nil {
                            Button { Task { await focus.start(step) } } label: {
                                Image(systemName: "play.fill").font(.footnote)
                                    .frame(width: 36, height: 36)
                                    .overlay(Circle().stroke(Color.orielInk, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Start \(step.minutes) minutes")
                        }
                    }
                    .padding(.vertical, 10)
                    if step.id != steps.last?.id { Divider().overlay(Color.orielRule) }
                }
                GroupRule()
                if steps.contains(where: { $0.doneAt == nil && $0.scheduledFor != nil }) {
                    Button("Put these sessions in my calendar") {
                        Task {
                            let added = await ActionService(context: context).addStudySessions(for: intention)
                            sessionsMessage = added > 0
                                ? String(localized: "Added \(added) sessions to Calendar. You can undo below.")
                                : String(localized: "Oriel can’t add to Calendar. You can allow it in Settings.")
                        }
                    }
                    .buttonStyle(.orielPrimary).padding(.top, 16)
                    if let sessionsMessage {
                        Text(sessionsMessage).font(.orielCaption).foregroundStyle(Color.orielInkSecondary).padding(.top, 6)
                    }
                }
                Button(intention.wantsStudyPlan ? String(localized: "Change answers and plan again") : String(localized: "Make a new plan")) { makePlan() }
                .font(.orielCaption).foregroundStyle(Color.orielInk).frame(minHeight: 44)
                .disabled(planning)
            }
        }
    }

    // MARK: Added outside Oriel

    private var added: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Added").font(.orielBodyStrong).padding(.bottom, 10)
            GroupRule()
            ForEach(actions) { record in
                HStack {
                    Label(record.kind == .calendarEvent ? String(localized: "Calendar") :
                          record.kind == .reminder ? String(localized: "Reminders") : String(localized: "Plan"),
                          systemImage: record.kind == .calendarEvent ? "calendar" : record.kind == .reminder ? "checklist" : "list.number")
                        .font(.orielBody)
                    Spacer()
                    Button("Undo") { Task { try? await ActionService(context: context).undo(record); save() } }
                        .font(.orielCaption).foregroundStyle(Color.orielInk)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .overlay(Capsule().stroke(Color.orielInk, lineWidth: 1))
                }
                .padding(.vertical, 10)
            }
            GroupRule()
        }
    }

    private func original(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What you gave me").font(.orielBodyStrong)
            Text(text).font(.orielBody).foregroundStyle(Color.orielInkSecondary)
                .textSelection(.enabled)
        }
    }

    /// "Tue 8 Dec, 18:30 · 45 min", or just the length when unscheduled.
    private func stepMeta(_ step: Step) -> String {
        let length = String(localized: "\(step.minutes) min")
        guard let when = step.scheduledFor else { return length }
        return when.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()) + ", " + length
    }

    /// Exams, assignments and deadlines get the questions first; the rest plan straight away.
    private func makePlan() {
        if intention.wantsStudyPlan {
            showSetup = true
        } else {
            Task { planning = true; await PlanService(context: context).makePlan(for: intention); planning = false; save() }
        }
    }

    private func delete() {
        if let item = intention.givenItem { context.delete(item) }
        context.delete(intention)
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()
        dismiss()
    }

    private func save() {
        intention.updatedAt = .now
        try? context.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
