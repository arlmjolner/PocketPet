import SwiftUI
import WidgetKit
import SwiftData
import ActivityKit
import OrielModel
import OrielDesign
import OrielIntelligence

@main
struct OrielWidgets: WidgetBundle {
    init() { OrielFonts.register() }

    var body: some Widget {
        NextStepWidget()
        FocusLiveActivity()
    }
}

// MARK: - Next step widget

struct NextStepEntry: TimelineEntry {
    let date: Date
    let stepID: UUID?
    let title: String?
    let detail: String
}

struct NextStepProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextStepEntry {
        NextStepEntry(date: .now, stepID: nil, title: String(localized: "Write a rough outline"), detail: String(localized: "20 min, due in 14 days"))
    }

    func getSnapshot(in context: Context, completion: @escaping (NextStepEntry) -> Void) {
        Task { @MainActor in completion(context.isPreview ? placeholder(in: context) : Self.entry(at: .now)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextStepEntry>) -> Void) {
        Task { @MainActor in
            // One entry per hour so the sky changes; the app reloads timelines when steps change.
            let now = Date.now
            let entries = (0..<6).map { hour in
                Self.entry(at: Calendar.current.date(byAdding: .hour, value: hour, to: now) ?? now)
            }
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }

    @MainActor
    static func entry(at date: Date) -> NextStepEntry {
        let context = SharedStore.container.mainContext
        let all = (try? context.fetch(FetchDescriptor<Intention>(predicate: #Predicate { !$0.archived }))) ?? []
        guard let next = NextStepEngine.next(all, now: date) else {
            return NextStepEntry(date: date, stepID: nil, title: nil, detail: "")
        }
        let detail = next.step.map { String(localized: "\($0.minutes) min, \(next.reason.lowercased())") } ?? next.reason
        return NextStepEntry(date: date, stepID: next.step?.id,
                             title: next.step?.title ?? next.intention.title, detail: detail)
    }
}

struct NextStepWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.oriel.next-step", provider: NextStepProvider()) { entry in
            NextStepWidgetView(entry: entry)
                .environment(\.companionShape, OrielPrefs.companionShape)
                .containerBackground(Color.orielWall, for: .widget)
                .widgetURL(URL(string: "oriel://now"))
        }
        .configurationDisplayName("Next step")
        .description("The one thing to do next, with the window.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct NextStepWidgetView: View {
    let entry: NextStepEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("Next step").font(.caption2).widgetAccentable()
                Text(entry.title ?? String(localized: "Nothing waiting")).font(.headline).lineLimit(2)
            }
        case .systemMedium:
            HStack(spacing: 16) {
                window(width: 96)
                text
            }
        default:
            VStack(alignment: .leading, spacing: 8) {
                window(width: 52)
                text
            }
        }
    }

    private func window(width: CGFloat) -> some View {
        OrielWindow(sky: OrielPrefs.widgetSky(at: entry.date), width: width) {
            CompanionView(mood: OrielPrefs.widgetSky(at: entry.date) == .night ? .sleeping : .idle)
                .frame(width: width * 0.36, height: width * 0.3)
        }
    }

    @ViewBuilder private var text: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title = entry.title {
                Text(title).font(.orielHeadline(family == .systemSmall ? 17 : 20)).lineLimit(3)
                Text(entry.detail).font(.orielCaption).foregroundStyle(Color.orielInkSecondary).lineLimit(1)
                if family == .systemMedium, let id = entry.stepID {
                    Button(intent: CompleteStepIntent(stepID: id)) {
                        Text("Done").font(.orielCaption)
                            .padding(.horizontal, 12).padding(.vertical, 4)
                            .overlay(Capsule().stroke(Color.orielInk, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            } else {
                Text("Nothing waiting").font(.orielHeadline(18))
                Text("Give me something.").font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Focus Live Activity

struct FocusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            HStack(spacing: 16) {
                OrielWindow(sky: SkyState(rawValue: context.state.sky) ?? .afternoon, width: 52) {
                    CompanionView(mood: .focusing).frame(width: 20, height: 17)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.stepTitle).font(.orielBodyStrong).lineLimit(2)
                    Text(context.attributes.intentionTitle).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                }
                Spacer()
                FocusTime(state: context.state).font(.orielHeadline(30))
            }
            .padding(16)
            .environment(\.companionShape, OrielPrefs.companionShape)
            .activityBackgroundTint(Color.orielWall)
            .activitySystemActionForegroundColor(Color.orielInk)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ArchShape().stroke(.white, lineWidth: 1.5).frame(width: 22, height: 30).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    FocusTime(state: context.state).font(.title2.monospacedDigit())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.attributes.stepTitle).font(.headline).lineLimit(1)
                }
            } compactLeading: {
                ArchShape().stroke(.white, lineWidth: 1.5).frame(width: 12, height: 16)
            } compactTrailing: {
                FocusTime(state: context.state).monospacedDigit().frame(maxWidth: 44)
            } minimal: {
                ArchShape().stroke(.white, lineWidth: 1.5).frame(width: 12, height: 16)
            }
            .widgetURL(URL(string: "oriel://focus"))
        }
    }
}

/// Counts down on its own while running; shows the frozen time while paused.
private struct FocusTime: View {
    let state: FocusActivityAttributes.ContentState

    var body: some View {
        if let end = state.endDate, end > .now {
            Text(timerInterval: Date.now...end, countsDown: true)
        } else if let paused = state.pausedRemaining {
            Text(Duration.seconds(paused), format: .time(pattern: .minuteSecond))
        } else {
            Text("Done")
        }
    }
}
