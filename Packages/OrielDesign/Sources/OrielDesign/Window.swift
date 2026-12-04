import SwiftUI

/// The sky inside the window. Colour only ever appears here.
public enum SkyState: String, CaseIterable, Sendable {
    case morning, afternoon, dusk, night, fogged

    public var colors: [Color] {
        switch self {
        case .morning:   [Color(hex: 0xBFD9F2), Color(hex: 0xFDE7C8)]
        case .afternoon: [Color(hex: 0x9DB7E8), Color(hex: 0xC9C3E6), Color(hex: 0xF6C9A8), Color(hex: 0xF4B38E)]
        case .dusk:      [Color(hex: 0xF08F6E), Color(hex: 0x6F5A9E)]
        case .night:     [Color(hex: 0x0E1640), Color(hex: 0x1E2A66), Color(hex: 0x3B3A7A)]
        case .fogged:    [Color(hex: 0xC9CCD3), Color(hex: 0xE7E8EB)]
        }
    }

    /// v1 rule from the architecture spec: fixed hours, plus dusk before the next commitment.
    public static func current(at date: Date = .now,
                               minutesToNextCommitment: Int? = nil,
                               aiAvailable: Bool = true,
                               calendar: Calendar = .current) -> SkyState {
        guard aiAvailable else { return .fogged }
        if let minutes = minutesToNextCommitment, (0...20).contains(minutes) { return .dusk }
        switch calendar.component(.hour, from: date) {
        case 6..<11: return .morning
        case 11..<18: return .afternoon
        case 18..<22: return .dusk
        default: return .night
        }
    }
}

/// Arch shape: a rectangle with a full semicircle on top.
public struct ArchShape: InsettableShape {
    var inset: CGFloat = 0
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let radius = r.width / 2
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        path.addArc(center: CGPoint(x: r.midX, y: r.minY + radius), radius: radius,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        path.closeSubpath()
        return path
    }

    public func inset(by amount: CGFloat) -> ArchShape {
        var copy = self
        copy.inset += amount
        return copy
    }
}

/// The oriel window: black frame line, sky, sill, and whatever sits on the sill.
public struct OrielWindow<Sill: View>: View {
    let sky: SkyState
    let width: CGFloat
    let sill: Sill

    public init(sky: SkyState, width: CGFloat, @ViewBuilder sill: () -> Sill) {
        self.sky = sky
        self.width = width
        self.sill = sill()
    }

    private var height: CGFloat { width * 1.21 }
    private var framePadding: CGFloat { max(3, width * 0.04) }

    public var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                LinearGradient(colors: sky.colors, startPoint: .top, endPoint: .bottom)
                    .clipShape(ArchShape())
                    .padding([.top, .horizontal], framePadding)
                sill
            }
            .frame(width: width, height: height)
            .overlay(ArchShape().stroke(Color.orielInk, lineWidth: 1).padding(.bottom, -1))
            Rectangle()
                .strokeBorder(Color.orielInk, lineWidth: 1)
                .frame(width: width + 14, height: 5)
                .accessibilityHidden(true)
        }
        .animation(.easeInOut(duration: 1.2), value: sky)
    }
}
