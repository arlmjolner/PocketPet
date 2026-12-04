import SwiftUI
import SwiftData
import OrielModel
import OrielDesign

/// Focus (UX spec 3.3): the window and the companion, eyes closed, one step and a big
/// timer. When time is up: "Did you finish?" with Done, Keep going, or Stop.
struct FocusView: View {
    @Environment(FocusController.self) private var focus
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let session = focus.session {
            content(session)
        } else {
            Color.orielWall.ignoresSafeArea()
        }
    }

    private func content(_ session: FocusController.Session) -> some View {
        VStack(spacing: 0) {
            Text(session.intentionTitle)
                .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
                .padding(.top, 24)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                let progress = session.clock.progress(at: context.date)
                VStack(spacing: 28) {
                    OrielWindow(sky: .current(at: context.date), width: 200) {
                        CompanionView(mood: focus.timeIsUp ? .idle : .focusing)
                            .frame(width: 72, height: 60)
                    }
                    .overlay(alignment: .bottom) {
                        // The sill fills as time passes: a quiet progress line.
                        GeometryReader { geo in
                            Rectangle().fill(Color.orielInk)
                                .frame(width: geo.size.width * progress, height: 2)
                        }
                        .frame(width: 200, height: 2)
                        .offset(y: 10)
                        .accessibilityHidden(true)
                    }
                    timer(session, at: context.date)
                }
            }
            .padding(.top, 28)

            Text(session.stepTitle)
                .font(.orielHeadline(28))
                .multilineTextAlignment(.center)
                .padding(.top, 24)
                .padding(.horizontal, OrielSpace.margin)

            Spacer(minLength: 24)
            controls(session).padding(.horizontal, OrielSpace.margin).padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity)
        .background(Color.orielWall)
        .sensoryFeedback(.success, trigger: focus.timeIsUp) { _, new in new }
    }

    @ViewBuilder
    private func timer(_ session: FocusController.Session, at now: Date) -> some View {
        Group {
            if focus.timeIsUp {
                Text("Time’s up")
            } else if let end = session.clock.endDate {
                Text(timerInterval: now...max(now, end), countsDown: true)
            } else {
                Text(Duration.seconds(session.clock.remaining(at: now)), format: .time(pattern: .minuteSecond))
            }
        }
        .font(.orielTimer)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .foregroundStyle(session.clock.isPaused ? Color.orielInkSecondary : Color.orielInk)
        .accessibilityAddTraits(.updatesFrequently)
    }

    @ViewBuilder
    private func controls(_ session: FocusController.Session) -> some View {
        VStack(spacing: 6) {
            if focus.timeIsUp {
                Text("Did you finish this step?").font(.orielBody).padding(.bottom, 10)
                Button("Yes, it’s done") { Task { await focus.finish(stepDone: true, context: context) } }
                    .buttonStyle(.orielPrimary)
                Button("Keep going 10 more minutes") { focus.keepGoing() }
                    .font(.orielBodyStrong).foregroundStyle(Color.orielInk).frame(minHeight: 44)
                Button("Stop for now") { Task { await focus.finish(stepDone: false, context: context) } }
                    .font(.orielCaption).foregroundStyle(Color.orielInkSecondary).frame(minHeight: 44)
            } else {
                Button(session.clock.isPaused ? "Resume" : "Pause") {
                    session.clock.isPaused ? focus.resume() : focus.pause()
                }
                .buttonStyle(.orielPrimary)
                HStack {
                    Button("Done early") { Task { await focus.finish(stepDone: true, context: context) } }
                    Spacer()
                    Button("Stop") { Task { await focus.finish(stepDone: false, context: context) } }
                }
                .font(.orielBodyStrong).foregroundStyle(Color.orielInk)
                .frame(minHeight: 44)
            }
        }
    }
}
