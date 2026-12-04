import SwiftUI
import SwiftData
import OrielModel
import OrielDesign
import OrielIntelligence
import OrielActions

/// Confirm (UX spec 3.6): shows exactly what will be written and where, writes only on
/// one clear tap, then offers undo for each write.
struct ConfirmView: View {
    let intention: Intention
    var onFinish: () -> Void

    @Environment(\.modelContext) private var context
    @State private var drafts: [ActionDraft] = []
    @State private var phase: Phase = .review
    @State private var done: [ActionRecord] = []
    @State private var failures: [String] = []

    enum Phase { case review, working, finished }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(phase == .finished ? "Done" : "Before I do anything")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                Text(phase == .finished ? headlineDone : "Here’s what I’ll add.")
                    .font(.orielHeadline(28)).padding(.top, 4)

                VStack(spacing: 0) {
                    GroupRule()
                    ForEach(drafts) { draft in
                        row(draft)
                        if draft.id != drafts.last?.id { Divider().overlay(Color.orielRule) }
                    }
                    GroupRule()
                }
                .padding(.top, 24)

                ForEach(failures, id: \.self) { message in
                    Label(message, systemImage: "exclamationmark.circle")
                        .font(.orielCaption).foregroundStyle(Color.orielDestructive)
                        .padding(.top, 12)
                }

                if phase == .review {
                    Text("Nothing is added until you tap the button. You can undo each one afterwards.")
                        .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                        .padding(.top, 16)
                }
            }
            .padding(.horizontal, OrielSpace.margin)
            .padding(.top, 8)
        }
        .background(Color.orielWall)
        .safeAreaInset(edge: .bottom) { footer }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if drafts.isEmpty { drafts = ActionService.drafts(for: intention) } }
    }

    private var ready: [ActionDraft] { drafts.filter { $0.blocker == nil } }

    private var headlineDone: String {
        done.isEmpty ? String(localized: "Nothing was added.") : String(localized: "Added \(done.count) things.")
    }

    // MARK: Rows

    private func row(_ draft: ActionDraft) -> some View {
        let record = done.first { recordMatches($0, draft) }
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol(draft.kind))
                .font(.system(size: 18)).frame(width: 24).padding(.top, 2)
                .foregroundStyle(Color.orielInk)
            VStack(alignment: .leading, spacing: 3) {
                Text(draft.destination).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                Text(draft.title).font(.orielBody)
                if let date = draft.date {
                    Text(draft.allDay ? date.formatted(date: .complete, time: .omitted)
                                      : date.formatted(date: .complete, time: .shortened))
                        .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                }
                if let blocker = draft.blocker {
                    Text(blocker).font(.orielCaption).foregroundStyle(Color.orielDestructive)
                }
            }
            Spacer(minLength: 8)
            if let record {
                Button(record.undone ? "Undone" : "Undo") { Task { await undo(record) } }
                    .font(.orielCaption)
                    .disabled(record.undone)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .overlay(Capsule().stroke(Color.orielInk, lineWidth: 1))
                    .foregroundStyle(Color.orielInk)
            }
        }
        .padding(.vertical, OrielSpace.row + 2)
        .accessibilityElement(children: .combine)
    }

    private func symbol(_ kind: ActionKind) -> String {
        switch kind {
        case .calendarEvent: "calendar"
        case .reminder: "checklist"
        case .plan: "list.number"
        }
    }

    private func recordMatches(_ record: ActionRecord, _ draft: ActionDraft) -> Bool {
        record.kind == draft.kind
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        VStack(spacing: 10) {
            switch phase {
            case .review:
                Button(ready.isEmpty ? String(localized: "Just save it") : String(localized: "Add \(ready.count) things")) {
                    Task { await perform() }
                }
                .buttonStyle(.orielPrimary)
            case .working:
                Button("Adding…") {}.buttonStyle(.orielPrimary).disabled(true).opacity(0.4)
            case .finished:
                Button("Done", action: onFinish).buttonStyle(.orielPrimary)
            }
        }
        .padding(.horizontal, OrielSpace.margin)
        .padding(.vertical, 12)
        .background(Color.orielWall)
    }

    // MARK: Actions

    private func perform() async {
        phase = .working
        let outcome = await ActionService(context: context).perform(ready, for: intention)
        done = outcome.done
        failures = outcome.failed.map(\.message)
        MemoryService(context: context).learnFromChoices()
        withAnimation { phase = .finished }
    }

    private func undo(_ record: ActionRecord) async {
        do {
            try await ActionService(context: context).undo(record)
        } catch {
            failures.append(String(localized: "Couldn’t undo that. You can remove it in Calendar or Reminders."))
        }
    }
}
