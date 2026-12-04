import SwiftUI
import SwiftData
import OrielModel
import OrielDesign
import OrielIntelligence

/// Memory & brains (UX spec 3.9), opened from Settings: how Oriel thinks, and what it
/// has learned, each memory with its own switch.
struct MemoryAndBrainsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AIStatus.self) private var ai
    @Query(sort: \Memory.createdAt, order: .reverse) private var memories: [Memory]
    @State private var newMemory = ""

    var body: some View {
        List {
            brains
            memorySection
        }
        .scrollContentBackground(.hidden)
        .background(Color.orielWall)
        .navigationTitle("Memory & brains")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var brains: some View {
        Section {
            brainRow("iphone", "On this iPhone",
                     detail: ai.state.isAvailable ? String(localized: "Apple Intelligence, ready") : ai.state.reason,
                     selected: true)
            brainRow("lock.icloud", "Private Cloud Compute",
                     detail: String(localized: "For longer documents. Coming in an update."), selected: false)
                .foregroundStyle(Color.orielInkSecondary)
        } header: {
            Text("How I think")
        } footer: {
            Text("What you give me is read on this iPhone. It isn’t uploaded or used to train anything.")
        }
    }

    private func brainRow(_ symbol: String, _ title: LocalizedStringKey, detail: String, selected: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.orielBodyStrong)
                Text(detail).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            }
            Spacer()
            if selected { Image(systemName: "checkmark") }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var memorySection: some View {
        Section {
            if memories.isEmpty {
                Text("Nothing yet. When I notice how you like things, it shows up here, and you can switch it off.")
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            }
            ForEach(memories) { memory in
                Toggle(isOn: Binding(get: { memory.enabled }, set: { memory.enabled = $0; try? context.save() })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(memory.statement).font(.orielBody)
                        Text(memory.source).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                    }
                }
                .tint(Color.orielInk)
            }
            .onDelete { offsets in
                for i in offsets { context.delete(memories[i]) }
                try? context.save()
            }
            HStack {
                TextField("Tell me something to remember", text: $newMemory, axis: .vertical)
                    .font(.orielBody)
                    .onSubmit(addMemory)
                Button("Add", action: addMemory)
                    .disabled(newMemory.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("What I’ve learned")
        } footer: {
            Text("For example: “I work best after lunch.” I use these when I make plans.")
        }
    }

    private func addMemory() {
        MemoryService(context: context).remember(newMemory)
        newMemory = ""
    }
}
