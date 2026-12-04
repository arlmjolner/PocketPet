import SwiftUI
import OrielDesign
import OrielIntelligence

/// First launch (UX spec 3.1). Four short pages, then straight to Give: the first felt
/// moment is Oriel reading something real, not a tour. No permission is asked here;
/// each one is asked the first time it's needed.
struct OnboardingView: View {
    var onFinish: () -> Void

    @Environment(AIStatus.self) private var ai
    @Environment(Purchases.self) private var purchases
    @State private var showUnlock = false
    @AppStorage(OrielPrefs.Key.companionShape, store: OrielPrefs.suite) private var shapeRaw = CompanionShape.blob.rawValue
    @AppStorage(OrielPrefs.Key.companionName, store: OrielPrefs.suite) private var name = ""
    @State private var page = Page.welcome
    @FocusState private var nameFocused: Bool

    enum Page: Int, CaseIterable { case welcome, companion, brain, permissions }

    private var shape: CompanionShape { CompanionShape(rawValue: shapeRaw) ?? .blob }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OrielWindow(sky: page == .brain && !ai.state.isAvailable ? .fogged : .current(), width: 168) {
                CompanionView(shape: shape, mood: .idle, onPoke: {})
                    .frame(width: 62, height: 52)
                    .id(shapeRaw)
                    .transition(.scale.combined(with: .opacity))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
            .animation(.spring(duration: 0.35), value: shapeRaw)

            Group {
                switch page {
                case .welcome: welcome
                case .companion: companion
                case .brain: brain
                case .permissions: permissions
                }
            }
            .padding(.top, 32)
            .transition(.opacity)

            Spacer(minLength: 16)
            footer
        }
        .padding(.horizontal, OrielSpace.margin)
        .padding(.bottom, 12)
        .background(Color.orielWall)
        .animation(.easeInOut(duration: 0.25), value: page)
        .sheet(isPresented: $showUnlock) { UnlockView() }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hello. I’m the one at the window.").font(.orielHeadline(32))
            Text("Give me anything: a photo of a handout, a message, a bill. I’ll work out what it is, and show you the one next step.")
                .font(.orielBody).foregroundStyle(Color.orielInkSecondary)
        }
    }

    private var companion: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Who sits by your window?").font(.orielHeadline(32))
            HStack(spacing: 12) {
                ForEach(CompanionShape.allCases, id: \.self) { option in
                    let locked = !option.isFree && !purchases.hasLifetime
                    Button {
                        if locked { showUnlock = true } else { shapeRaw = option.rawValue }
                    } label: {
                        CompanionView(shape: option)
                            .frame(width: 44, height: 40)
                            .allowsHitTesting(false)
                            .opacity(locked ? 0.35 : 1)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .stroke(Color.orielInk, lineWidth: option == shape ? 1.5 : 0.5))
                            .overlay(alignment: .topTrailing) {
                                if locked { Image(systemName: "lock.fill").font(.caption2).padding(6) }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(option.rawValue.capitalized))
                    .accessibilityHint(locked ? Text("Comes with lifetime") : Text(""))
                    .accessibilityAddTraits(option == shape ? .isSelected : [])
                }
            }
            TextField("Give it a name (optional)", text: $name)
                .font(.orielBody)
                .focused($nameFocused)
                .submitLabel(.done)
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.orielInk).frame(height: 1) }
        }
    }

    private var brain: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ai.state.isAvailable ? "I think on this iPhone." : "The window is fogged for now.")
                .font(.orielHeadline(32))
            Text(ai.state.isAvailable
                 ? "I use Apple Intelligence, right here. What you give me isn’t uploaded or used to train anything."
                 : "\(ai.state.reason) Everything you give me is still saved, and I’ll read it once the window clears.")
                .font(.orielBody).foregroundStyle(Color.orielInkSecondary)
            Text("You can change how I think later, in Memory & brains.")
                .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
        }
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("I’ll ask only when I need to.").font(.orielHeadline(32)).padding(.bottom, 16)
            GroupRule()
            ask("calendar", "Calendar and Reminders", "When you approve adding something")
            Divider().overlay(Color.orielRule)
            ask("bell", "Notifications", "When you first start a Focus timer")
            Divider().overlay(Color.orielRule)
            ask("camera", "Camera", "When you first scan something")
            GroupRule()
        }
    }

    private func ask(_ symbol: String, _ title: LocalizedStringKey, _ when: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: symbol).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.orielBodyStrong)
                Text(when).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            }
        }
        .padding(.vertical, OrielSpace.row)
        .accessibilityElement(children: .combine)
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                ForEach(Page.allCases, id: \.self) { p in
                    Capsule().fill(p == page ? Color.orielInk : Color.orielRule)
                        .frame(width: p == page ? 18 : 6, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Page \(page.rawValue + 1) of \(Page.allCases.count)"))

            Button(page == .permissions ? "Give me your first thing" : "Continue") {
                nameFocused = false
                if let next = Page(rawValue: page.rawValue + 1) { page = next } else { onFinish() }
            }
            .buttonStyle(.orielPrimary)
        }
        .frame(maxWidth: .infinity)
    }
}
