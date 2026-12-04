import Foundation
import Observation
import FoundationModels

/// Whether Apple Intelligence can read things right now. Drives No-AI mode (UX spec 3.10).
@Observable @MainActor
public final class AIStatus {
    public enum State: Equatable, Sendable {
        case available
        /// This iPhone can't run Apple Intelligence. Hide the Settings button.
        case deviceNotEligible
        /// Turned off in Settings.
        case notEnabled
        /// Model still downloading.
        case downloading
        /// Anything else the system reports.
        case unavailable

        public var isAvailable: Bool { self == .available }

        /// The reason line on the fogged-window screen.
        public var reason: String {
            switch self {
            case .available: ""
            case .deviceNotEligible: String(localized: "Apple Intelligence isn’t available on this iPhone.")
            case .notEnabled: String(localized: "Apple Intelligence is turned off.")
            case .downloading: String(localized: "Apple Intelligence is still downloading.")
            case .unavailable: String(localized: "Apple Intelligence isn’t ready yet.")
            }
        }

        public var canOpenSettings: Bool { self == .notEnabled || self == .downloading }
    }

    public private(set) var state: State = .unavailable
    /// Languages the model supports here. Oriel launches in English and Spanish.
    public private(set) var languageSupported = true

    public init() { refresh() }

    /// Call at launch and whenever the scene becomes active.
    public func refresh() {
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available: state = .available
        case .unavailable(.deviceNotEligible): state = .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled): state = .notEnabled
        case .unavailable(.modelNotReady): state = .downloading
        case .unavailable: state = .unavailable
        }
        languageSupported = model.supportedLanguages.contains(Locale.current.language)
    }
}
