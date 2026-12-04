import SwiftUI

/// The companion's shape, chosen in onboarding.
public enum CompanionShape: String, CaseIterable, Codable, Sendable {
    case blob, pebble, drop, cloud

    /// Corner radii that give each shape its outline.
    func radii(width w: CGFloat, height h: CGFloat) -> (top: CGFloat, bottom: CGFloat) {
        switch self {
        case .blob: (w / 2, 6)
        case .pebble: (h / 2, h / 2.4)
        case .drop: (w / 2, w / 3)
        case .cloud: (h / 2.2, 10)
        }
    }

    /// Width : height ratio of the silhouette.
    var aspect: CGFloat {
        switch self {
        case .blob: 88 / 72
        case .pebble: 110 / 56
        case .drop: 70 / 92
        case .cloud: 104 / 66
        }
    }
}

/// What the companion is doing. Drives motion and eyes (UX spec, section 6).
public enum CompanionMood: Sendable {
    case idle, thinking, focusing, resting, sleeping
}

/// The silhouette on the window sill. Tap to poke; it hops and asks for a line to say.
public struct CompanionView: View {
    /// Nil uses the shape chosen in onboarding (the `companionShape` environment value).
    let shape: CompanionShape?
    let mood: CompanionMood
    let lookingAtAction: Bool
    let onPoke: (() -> Void)?

    @State private var hops = 0
    @State private var blink = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.companionShape) private var chosenShape

    private var resolvedShape: CompanionShape { shape ?? chosenShape }

    public init(shape: CompanionShape? = nil,
                mood: CompanionMood = .idle,
                lookingAtAction: Bool = false,
                onPoke: (() -> Void)? = nil) {
        self.shape = shape
        self.mood = mood
        self.lookingAtAction = lookingAtAction
        self.onPoke = onPoke
    }

    public var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = w / resolvedShape.aspect
            silhouette(width: w, height: h)
                .frame(width: w, height: proxy.size.height, alignment: .bottom)
        }
        .contentShape(Rectangle())
        .onTapGesture { poke() }
        .accessibilityElement()
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(onPoke == nil ? [] : .isButton)
        .task(id: mood) { await blinkLoop() }
    }

    private func silhouette(width w: CGFloat, height h: CGFloat) -> some View {
        let r = resolvedShape.radii(width: w, height: h)
        return UnevenRoundedRectangle(topLeadingRadius: r.top, bottomLeadingRadius: r.bottom,
                                      bottomTrailingRadius: r.bottom, topTrailingRadius: r.top)
            .fill(Color.black)
            .frame(width: w, height: h)
            .overlay(alignment: .top) { eyes(width: w, height: h) }
            .keyframeAnimator(initialValue: Hop(), trigger: hops) { content, value in
                content
                    .scaleEffect(x: value.squashX, y: value.squashY, anchor: .bottom)
                    .offset(y: value.lift)
            } keyframes: { _ in
                KeyframeTrack(\.lift) {
                    SpringKeyframe(-h * 0.25, duration: 0.2)
                    SpringKeyframe(0, duration: 0.3)
                }
                KeyframeTrack(\.squashY) {
                    LinearKeyframe(1.08, duration: 0.2)
                    LinearKeyframe(0.9, duration: 0.15)
                    SpringKeyframe(1, duration: 0.2)
                }
                KeyframeTrack(\.squashX) {
                    LinearKeyframe(0.94, duration: 0.2)
                    LinearKeyframe(1.08, duration: 0.15)
                    SpringKeyframe(1, duration: 0.2)
                }
            }
            .phaseAnimator(reduceMotion ? [1.0] : [1.0, 1.04]) { content, scale in
                content.scaleEffect(x: scale, y: 2 - scale, anchor: .bottom)
            } animation: { _ in
                .easeInOut(duration: mood == .focusing ? 2.5 : 2)
            }
    }

    private func eyes(width w: CGFloat, height h: CGFloat) -> some View {
        let closed = mood == .sleeping || mood == .focusing || blink
        let eyeW = max(4, w * 0.08)
        let eyeH = closed ? 2 : max(7, w * 0.15)
        return HStack(spacing: w * 0.22) {
            Capsule().fill(Color.white).frame(width: eyeW, height: eyeH)
            Capsule().fill(Color.white).frame(width: eyeW, height: eyeH)
        }
        .offset(x: lookingAtAction ? w * 0.05 : 0,
                y: h * (mood == .thinking ? 0.26 : 0.38) + (lookingAtAction ? 3 : 0))
        .animation(.easeOut(duration: 0.25), value: lookingAtAction)
        .animation(.easeOut(duration: 0.12), value: closed)
    }

    private func poke() {
        guard let onPoke else { return }
        if !reduceMotion { hops += 1 }
        onPoke()
    }

    private func blinkLoop() async {
        guard mood == .idle || mood == .thinking else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(4.2))
            blink = true
            try? await Task.sleep(for: .milliseconds(140))
            blink = false
        }
    }

    private var accessibilityText: Text {
        switch mood {
        case .sleeping: Text("Your companion is asleep. Tap to wake it.")
        case .focusing: Text("Your companion is focusing with you.")
        default: Text("Your companion. Tap to say hi.")
        }
    }
}

private struct Hop {
    var lift: CGFloat = 0
    var squashX: CGFloat = 1
    var squashY: CGFloat = 1
}

/// The lines the companion says when poked (UX spec, section 6).
public enum CompanionLines {
    public static let now = [
        String(localized: "Hi. Fifteen minutes is enough to start."),
        String(localized: "I’ll sit with you while you work."),
        String(localized: "That tickles."),
        String(localized: "Psst. The Start button is right below.")
    ]
    public static let night = [
        String(localized: "Mm? Still here. Sleep well."),
        String(localized: "Tomorrow is already planned. Rest."),
        String(localized: "Five more minutes…")
    ]
}

public extension EnvironmentValues {
    /// The companion chosen in onboarding; set once at the root of the app and the widgets.
    @Entry var companionShape: CompanionShape = .blob
}
