import SwiftUI
import SwiftData
import OrielModel
import OrielDesign
import OrielIntelligence
import WidgetKit

/// Now (UX spec 3.2): one next step, the window with the companion, and what's coming up.
struct NowView: View {
    var onGive: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(FocusController.self) private var focus
    @Query(filter: #Predicate<Intention> { !$0.archived }) private var intentions: [Intention]
    @State private var line: String?
    @State private var pokes = 0
    @State private var planning = false
    @State private var tick = Date.now
    @State private var showSettings = false
    @State private var setupFor: Intention?
    @AppStorage(OrielPrefs.Key.companionName, store: OrielPrefs.suite) private var companionName = ""

    private var sky: SkyState { .current(at: tick) }
    private var next: NextStep? { NextStepEngine.next(intentions, now: tick) }
    private var upcoming: [Intention] { Array(NextStepEngine.comingUp(intentions, now: tick).prefix(3)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                window
                if let next { stepBlock(next).padding(.top, 28) } else { empty.padding(.top, 28) }
                if !upcoming.isEmpty { comingUp.padding(.top, 36) }
            }
            .padding(.horizontal, OrielSpace.margin)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Color.orielWall)
        .overlay(alignment: .topTrailing) {
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").font(.system(size: 18))
                    .foregroundStyle(Color.orielInk).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Settings")
            .padding(.trailing, 8)
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(item: $setupFor) { intention in PlanSetupView(intention: intention) }
        .task {
            // Sky and "Due today" stay right if the app stays open.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                tick = .now
            }
        }
    }

    // MARK: Window and companion

    private var window: some View {
        VStack(spacing: 10) {
            OrielWindow(sky: sky, width: 168) {
                CompanionView(mood: sky == .night ? .sleeping : .idle,
                              lookingAtAction: next != nil,
                              onPoke: poke)
                    .frame(width: 62, height: 52)
            }
            Text(line ?? (companionName.isEmpty ? " " : companionName))
                .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                .contentTransition(.opacity)
                .accessibilityHidden(line == nil && companionName.isEmpty)
        }
        .frame(maxWidth: .infinity)
    }

    private func poke() {
        pokes += 1
        let lines = sky == .night ? CompanionLines.night : CompanionLines.now
        withAnimation { line = lines[pokes % lines.count] }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation { line = nil }
        }
    }

    // MARK: Next step

    private func stepBlock(_ next: NextStep) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your next step").font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            Text(next.step?.title ?? title(for: next.intention))
                .font(.orielHeadline(34))
                .padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            Text(meta(next)).font(.orielCaption).foregroundStyle(Color.orielInkSecondary).padding(.top, 8)

            if let step = next.step {
                Button(String(localized: "Start \(step.minutes) minutes")) { Task { await focus.start(step) } }
                    .buttonStyle(.orielPrimary).padding(.top, 24)
                HStack {
                    Button("Already done") { complete(next) }
                    Spacer()
                    Button("Not now") { skip(next) }
                }
                .font(.orielBodyStrong).foregroundStyle(Color.orielInk)
                .frame(minHeight: 44)
            } else if next.intention.kind == .assignment {
                Button(planning ? String(localized: "Planning…") : String(localized: "Make a plan")) {
                    Task { await plan(next.intention) }
                }
                .buttonStyle(.orielPrimary).disabled(planning).padding(.top, 24)
            } else {
                Button("Mark done") { complete(next) }.buttonStyle(.orielPrimary).padding(.top, 24)
                Button("Break it into steps") { Task { await plan(next.intention) } }
                    .font(.orielBodyStrong).foregroundStyle(Color.orielInk)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
        }
    }

    private func title(for intention: Intention) -> String {
        switch intention.kind {
        case .bill: String(localized: "Pay: \(intention.title)")
        default: intention.title
        }
    }

    private func meta(_ next: NextStep) -> String {
        var parts: [String] = []
        if let step = next.step { parts.append(String(localized: "\(step.minutes) min")); parts.append(next.intention.title) }
        parts.append(next.reason)
        return parts.joined(separator: ", ")
    }

    private func complete(_ next: NextStep) {
        withAnimation {
            if let step = next.step { step.doneAt = .now } else { next.intention.archived = true }
            if next.intention.progress >= 1 { next.intention.archived = true }
            line = String(localized: "Done. One less thing.")
        }
        try? context.save()
        MemoryService(context: context).learnStudyHabits()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func skip(_ next: NextStep) {
        withAnimation {
            next.step?.skippedUntil = .now.addingTimeInterval(4 * 3600)
            next.step?.skipCount += 1
        }
        try? context.save()
        MemoryService(context: context).learnStudyHabits()
    }

    private func plan(_ intention: Intention) async {
        if intention.wantsStudyPlan { setupFor = intention; return }
        planning = true
        await PlanService(context: context).makePlan(for: intention)
        planning = false
    }

    // MARK: Empty and coming up

    @ViewBuilder private var empty: some View {
        if upcoming.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Nothing waiting").font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                Text("Give me something and I’ll find the first step.")
                    .font(.orielHeadline(30)).padding(.top, 6)
                Button("Give something", action: onGive).buttonStyle(.orielPrimary).padding(.top, 24)
            }
        } else {
            // Things are coming, just nothing to do right now: say that, not "give me something".
            VStack(alignment: .leading, spacing: 0) {
                Text("Nothing to do right now").font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                Text("You’re clear. Here’s what’s coming.")
                    .font(.orielHeadline(30)).padding(.top, 6)
            }
        }
    }

    private var comingUp: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Coming up").font(.orielBodyStrong).padding(.bottom, 10)
            GroupRule()
            ForEach(upcoming) { item in
                HStack(alignment: .firstTextBaseline) {
                    Text(item.title).font(.orielBody).lineLimit(1)
                    Spacer()
                    if item.wantsStudyPlan && (item.steps ?? []).isEmpty {
                        // An exam with no plan yet: one tap to the questions.
                        Button("Plan") { setupFor = item }
                            .font(.orielCaption).foregroundStyle(Color.orielInk)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .overlay(Capsule().stroke(Color.orielInk, lineWidth: 1))
                    }
                    Text(item.dueDate?.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) ?? "")
                        .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                }
                .padding(.vertical, OrielSpace.row)
                if item.id != upcoming.last?.id { Divider().overlay(Color.orielRule) }
            }
            GroupRule()
        }
    }
}
