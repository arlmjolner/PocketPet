import Foundation
import OrielDesign

/// Small settings shared by the app and the widget (App Group defaults). In both targets.
enum OrielPrefs {
    nonisolated(unsafe) static let suite = UserDefaults(suiteName: "group.app.oriel") ?? .standard

    enum Key {
        static let onboarded = "onboarded"
        static let companionShape = "companionShape"
        static let companionName = "companionName"
        /// Cached lifetime entitlement (StoreKit is the source of truth; see Purchases).
        static let lifetime = "lifetime"
        /// "live" (follows the time of day) or a SkyState raw value. Lifetime only.
        static let windowTheme = "windowTheme"
        /// "system", "light" or "dark".
        static let appearance = "appearance"
    }

    static var hasLifetime: Bool { suite.bool(forKey: Key.lifetime) }

    /// The companion to draw, falling back to a free shape if lifetime was refunded.
    static var companionShape: CompanionShape {
        let chosen = CompanionShape(rawValue: suite.string(forKey: Key.companionShape) ?? "") ?? .blob
        return chosen.isFree || hasLifetime ? chosen : .blob
    }

    /// Sky for widgets and the Live Activity.
    static func widgetSky(at date: Date) -> SkyState {
        guard hasLifetime, let raw = suite.string(forKey: Key.windowTheme), raw != "live",
              let fixed = SkyState(rawValue: raw), fixed != .fogged else { return .current(at: date) }
        return fixed
    }
}

extension CompanionShape {
    /// Blob and pebble are free; drop and cloud come with lifetime (PRD: "all pet designs").
    var isFree: Bool { self == .blob || self == .pebble }
}
