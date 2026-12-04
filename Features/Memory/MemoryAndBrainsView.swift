import SwiftUI
import SwiftData
import WidgetKit
import OrielModel
import OrielDesign
import OrielIntelligence

/// Memory & brains (UX spec 3.9): how Oriel thinks, what it has learned (each switchable),
/// the companion, and forgetting everything.
struct MemoryAndBrainsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AIStatus.self) private var ai
    @Query(sort: \Memory.createdAt, order: .reverse) private var memories: [Memory]
    @AppStorage(OrielPrefs.Key.companionShape, store: OrielPrefs.suite) private var shapeRaw = CompanionShape.blob.rawValue
    @AppStorage(OrielPrefs.Key.companionName, store: OrielPrefs.suite) private var name = ""
    @State private var newMemory = ""
    @State private var confirmForget = false
    @State private var showUnlock = false
    @Environment(Purchases.self) private var purchases
    @AppStorage(OrielPrefs.Key.windowTheme, store: OrielPrefs.suite) private var windowTheme = "live"

    var body: some View {
        NavigationStack {
            List {
                brains
                memorySection
                companion
                lifetime
                sync
                Section {
                    Button("Forget everything", role: .destructive) { confirmForget = true }
                } footer: {
                    Text("Deletes everything you gave Oriel, every plan and memory, on this iPhone and in iCloud. Things already added to Calendar or Reminders stay there.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.orielWall)
            .navigationTitle("Memory & brains")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showUnlock) { UnlockView() }
            .confirmationDialog("Forget everything?", isPresented: $confirmForget, titleVisibility: .visible) {
                Button("Forget everything", role: .destructive, action: forget)
            } message: {
                Text("This can’t be undone.")
            }
        }
    }

    // MARK: Brains

    private var brains: some View {
        Section {
            brainRow("iphone", "On this iPhone", detail: ai.state.isAvailable ? String(localized: "Apple Intelligence, ready") : ai.state.reason,
                     selected: true)
            brainRow("lock.icloud", "Private Cloud Compute", detail: String(localized: "For longer documents. Coming in an update."),
                     selected: false)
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

    // MARK: Memory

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

    // MARK: Companion

    private var companion: some View {
        Section("Your companion") {
            HStack(spacing: 10) {
                ForEach(CompanionShape.allCases, id: \.self) { option in
                    let locked = !option.isFree && !purchases.hasLifetime
                    Button {
                        if locked { showUnlock = true } else { shapeRaw = option.rawValue }
                    } label: {
                        CompanionView(shape: option).frame(width: 34, height: 30).allowsHitTesting(false)
                            .opacity(locked ? 0.35 : 1)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .overlay(RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.orielInk, lineWidth: option.rawValue == shapeRaw ? 1.5 : 0.5))
                            .overlay(alignment: .topTrailing) {
                                if locked { Image(systemName: "lock.fill").font(.caption2).padding(5) }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(option.rawValue.capitalized))
                    .accessibilityAddTraits(option.rawValue == shapeRaw ? .isSelected : [])
                    .accessibilityHint(locked ? Text("Comes with lifetime") : Text(""))
                }
            }
            .onChange(of: shapeRaw) { WidgetCenter.shared.reloadAllTimelines() }
            TextField("Name", text: $name)
            Picker("Window in widgets", selection: Binding(
                get: { purchases.hasLifetime ? windowTheme : "live" },
                set: { value in
                    if value != "live" && !purchases.hasLifetime { showUnlock = true; return }
                    windowTheme = value
                    WidgetCenter.shared.reloadAllTimelines()
                })) {
                Text("Follows the time of day").tag("live")
                Text("Morning").tag(SkyState.morning.rawValue)
                Text("Afternoon").tag(SkyState.afternoon.rawValue)
                Text("Dusk").tag(SkyState.dusk.rawValue)
                Text("Night").tag(SkyState.night.rawValue)
            }
        }
    }

    // MARK: Lifetime and sync

    private var lifetime: some View {
        Section {
            if purchases.hasLifetime {
                Label("Lifetime unlocked. Thank you.", systemImage: "checkmark.seal")
            } else {
                Button("Keep Oriel for life") { showUnlock = true }
                Button("Restore purchase") { Task { await purchases.restore() } }
            }
        } footer: {
            if let message = purchases.message { Text(message) }
        }
    }

    private var sync: some View {
        Section {
            if FileManager.default.ubiquityIdentityToken != nil {
                Label("Synced with your iCloud account", systemImage: "icloud")
            } else {
                Label("iCloud is off. Everything stays on this iPhone.", systemImage: "icloud.slash")
            }
        } footer: {
            Text("Oriel uses your private iCloud database. Nobody else, Oriel included, can read it.")
        }
    }

    // MARK: Forget

    private func forget() {
        try? OrielStore.forgetEverything(in: context)
        WidgetCenter.shared.reloadAllTimelines()
        Task { await SpotlightIndexer.reindex(context: context) }
        dismiss()
    }
}
