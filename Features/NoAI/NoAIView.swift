import SwiftUI
import OrielDesign
import OrielIntelligence

/// No-AI mode (UX spec 3.10): the window fogs over, the reason is plain,
/// and the user sees what still works. Shown once per state change, never as a blocker.
struct NoAIView: View {
    let status: AIStatus
    var onContinue: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OrielWindow(sky: .fogged, width: 148) {
                CompanionView(mood: .resting).frame(width: 54, height: 44)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 32)

            Text("The window is fogged for now.")
                .font(.orielHeadline(30))
                .padding(.top, 28)
            Text(status.state.reason)
                .font(.orielBody).foregroundStyle(Color.orielInkSecondary)
                .padding(.top, 8)

            VStack(alignment: .leading, spacing: 0) {
                GroupRule()
                Text("What still works").font(.orielBodyStrong).padding(.vertical, 12)
                still("tray.and.arrow.down", "Give: everything is saved, and read once the window clears")
                still("timer", "Focus timer and your steps")
                still("magnifyingglass", "Find, by words you typed")
                GroupRule()
            }
            .padding(.top, 24)

            Spacer(minLength: 24)

            if status.state.canOpenSettings {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.orielPrimary)
            }
            Button("Continue without AI", action: onContinue)
                .font(.orielBodyStrong)
                .foregroundStyle(Color.orielInk)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .padding(.horizontal, OrielSpace.margin)
        .padding(.bottom, 16)
        .background(Color.orielWall)
    }

    private func still(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label { Text(text).font(.orielBody) } icon: {
            Image(systemName: symbol).foregroundStyle(Color.orielInk)
        }
        .padding(.vertical, 8)
    }
}
