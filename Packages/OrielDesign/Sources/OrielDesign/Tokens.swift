import SwiftUI
import CoreText

// MARK: - Colours (everything outside the window is black and white)

public extension Color {
    /// Background. White by day, black at night (Dark Mode).
    static let orielWall = Color(light: .white, dark: .black)
    /// Text, lines, primary buttons, the companion.
    static let orielInk = Color(light: .black, dark: .white)
    static let orielInkSecondary = Color(light: Color(hex: 0x555555), dark: Color(hex: 0xA6A6A6))
    static let orielRule = Color(light: Color(hex: 0xE2E2E2), dark: Color(hex: 0x333333))
    static let orielDestructive = Color(light: Color(hex: 0x9E3218), dark: Color(hex: 0xFF8A70))
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }
}

// MARK: - Type

public enum OrielFonts {
    public static let display = "BodoniModa-Regular"
    public static let text = "SchibstedGrotesk-Regular"
    public static let textSemibold = "SchibstedGrotesk-SemiBold"

    /// Registers the bundled fonts once at launch.
    public static func register() {
        let names = ["BodoniModa-Regular", "SchibstedGrotesk-Regular", "SchibstedGrotesk-SemiBold"]
        for name in names {
            guard let url = Bundle.module.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

public extension Font {
    /// Museum-caption headlines. Scales with Dynamic Type.
    static func orielHeadline(_ size: CGFloat = 32) -> Font {
        .custom(OrielFonts.display, size: size, relativeTo: .largeTitle)
    }
    static let orielBody = Font.custom(OrielFonts.text, size: 16, relativeTo: .body)
    static let orielBodyStrong = Font.custom(OrielFonts.textSemibold, size: 17, relativeTo: .headline)
    static let orielCaption = Font.custom(OrielFonts.text, size: 13, relativeTo: .footnote)
    static let orielTimer = Font.custom(OrielFonts.display, size: 64, relativeTo: .largeTitle)
        .monospacedDigit()
}

// MARK: - Spacing

public enum OrielSpace {
    public static let margin: CGFloat = 24
    public static let group: CGFloat = 24
    public static let row: CGFloat = 12
    public static let cardRadius: CGFloat = 22
}

// MARK: - Rules (lines, not boxes)

/// The 1.5 pt black rule that opens and closes a group.
public struct GroupRule: View {
    public init() {}
    public var body: some View {
        Rectangle().fill(Color.orielInk).frame(height: 1.5).accessibilityHidden(true)
    }
}

/// Primary capsule button: black fill, white label.
public struct OrielPrimaryButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.orielBodyStrong)
            .foregroundStyle(Color.orielWall)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Capsule().fill(Color.orielInk))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

public extension ButtonStyle where Self == OrielPrimaryButtonStyle {
    static var orielPrimary: OrielPrimaryButtonStyle { .init() }
}
