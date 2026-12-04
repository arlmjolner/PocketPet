import SwiftUI
import SwiftData
import OrielModel
import OrielDesign

/// Find tab (UX spec 3.7): everything given, and where each plan stands.
struct FindView: View {
    enum Filter: String, CaseIterable, Identifiable {
        case all = "All", plans = "Plans", deadlines = "Deadlines", notes = "Notes"
        var id: String { rawValue }
    }

    @Query(filter: #Predicate<Intention> { !$0.archived },
           sort: \Intention.updatedAt, order: .reverse)
    private var intentions: [Intention]

    @Query(filter: #Predicate<GivenItem> { $0.statusRaw == "queued" || $0.statusRaw == "understanding" },
           sort: \GivenItem.createdAt, order: .reverse)
    private var waiting: [GivenItem]

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @State private var search = ""
    @State private var filter: Filter = .all
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    filterChips
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: OrielSpace.margin, bottom: 8, trailing: OrielSpace.margin))
                }
                if !waiting.isEmpty {
                    Section("Waiting to be read") {
                        ForEach(waiting) { item in
                            WaitingRow(item: item)
                        }
                    }
                }
                Section {
                    ForEach(filtered) { intention in
                        NavigationLink(value: intention.id) {
                            IntentionRow(intention: intention)
                        }
                        .swipeActions {
                            Button("Archive", systemImage: "archivebox") { archive(intention) }
                                .tint(.orielInk)
                        }
                    }
                } footer: {
                    if !filtered.isEmpty {
                        Text("Each window fills with light as a plan moves forward.")
                            .font(.orielCaption)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.orielWall)
            .navigationTitle(Text("Where were we?"))
            .searchable(text: $search, prompt: Text("Search everything you gave me"))
            .onChange(of: router.findQuery, initial: true) { _, query in
                // Spotlight or "Open Thing" asked for this one.
                if let query { search = query; router.findQuery = nil }
            }
            .overlay { emptyState }
            .navigationDestination(for: UUID.self) { id in
                if let intention = intentions.first(where: { $0.id == id }) {
                    IntentionDetailView(intention: intention)
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }

    private var filtered: [Intention] {
        intentions.filter { intention in
            let matchesFilter: Bool = switch filter {
            case .all: true
            case .plans: !(intention.steps ?? []).isEmpty
            case .deadlines: intention.dueDate != nil
            case .notes: intention.kind == .note || intention.kind == .idea
            }
            guard matchesFilter else { return false }
            guard !search.isEmpty else { return true }
            let haystack = ([intention.title] + intention.fields.values
                            + [intention.givenItem?.text ?? ""]).joined(separator: " ")
            return haystack.localizedStandardContains(search)
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases) { option in
                    Button(LocalizedStringKey(option.rawValue)) { filter = option }
                        .font(.orielCaption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .foregroundStyle(filter == option ? Color.orielWall : Color.orielInk)
                        .background(Capsule().fill(filter == option ? Color.orielInk : Color.clear))
                        .overlay(Capsule().stroke(Color.orielInk, lineWidth: 1))
                        .accessibilityAddTraits(filter == option ? .isSelected : [])
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var emptyState: some View {
        if intentions.isEmpty && waiting.isEmpty {
            ContentUnavailableView {
                Label("Nothing here yet", systemImage: "square.stack")
            } description: {
                Text("Things you give me will wait here.")
            }
        } else if !search.isEmpty && filtered.isEmpty {
            ContentUnavailableView.search(text: search)
        }
    }

    private func archive(_ intention: Intention) {
        intention.archived = true
        intention.updatedAt = .now
        try? context.save()
    }
}

/// A plan row with its progress window: the arch fills with sky as steps get done.
private struct IntentionRow: View {
    let intention: Intention

    var body: some View {
        HStack(spacing: 14) {
            ProgressWindow(progress: intention.progress)
            VStack(alignment: .leading, spacing: 2) {
                Text(kindLine).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                Text(intention.title).font(.orielBodyStrong)
                if let detail { Text(detail).font(.orielCaption).foregroundStyle(Color.orielInkSecondary) }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var kindLine: String {
        let kind = intention.kind.rawValue.capitalized
        guard let due = intention.dueDate else { return kind }
        return "\(kind), due \(due.formatted(.dateTime.day().month(.abbreviated)))"
    }

    private var detail: String? {
        let steps = intention.steps ?? []
        guard !steps.isEmpty else { return nil }
        let done = steps.filter { $0.doneAt != nil }.count
        return String(localized: "\(done) of \(steps.count) steps done")
    }
}

private struct ProgressWindow: View {
    let progress: Double

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: SkyState.afternoon.colors, startPoint: .top, endPoint: .bottom)
                .frame(height: 42 * max(0, min(1, progress)))
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: 34, height: 42)
        .clipShape(ArchShape())
        .overlay(ArchShape().stroke(Color.orielInk, lineWidth: 1))
        .accessibilityLabel(Text("\(Int(progress * 100)) percent done"))
    }
}

private struct WaitingRow: View {
    let item: GivenItem

    var body: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(item.text.isEmpty ? String(localized: "Attachment") : item.text)
                .font(.orielBody).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Waiting to be read"))
    }
}

#Preview {
    FindView().modelContainer(try! OrielStore.makeContainer(.inMemory))
}
