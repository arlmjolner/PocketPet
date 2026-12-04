import Foundation
import Observation
import StoreKit
import WidgetKit

/// The one purchase (PRD, business model): a €24.99 non-consumable lifetime unlock.
/// Oriel stays free and unlimited; lifetime adds the other companions, a fixed window
/// for widgets and the Lock Screen, and the cloud brains when they ship.
@Observable @MainActor
final class Purchases {
    static let lifetimeID = "app.oriel.lifetime"

    private(set) var product: Product?
    private(set) var hasLifetime: Bool
    private(set) var isPurchasing = false
    var message: String?

    private var updates: Task<Void, Never>?

    init() {
        // Cached so the first frame (and the widget) is right before StoreKit answers.
        hasLifetime = OrielPrefs.suite.bool(forKey: OrielPrefs.Key.lifetime)
        updates = Task { [weak self] in
            // Purchases made elsewhere: Family Sharing, Ask to Buy approvals, refunds.
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task { await refresh() }
    }

    /// Loads the product and checks current entitlements.
    func refresh() async {
        if product == nil {
            product = try? await Product.products(for: [Self.lifetimeID]).first
        }
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.lifetimeID, t.revocationDate == nil {
                owned = true
            }
        }
        setLifetime(owned)
    }

    func buy() async {
        guard let product, !isPurchasing else { return }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                setLifetime(true)
            case .success(.unverified):
                message = String(localized: "The App Store couldn’t confirm this purchase. Try Restore in a moment.")
            case .pending:
                message = String(localized: "Waiting for approval. Oriel unlocks as soon as it’s approved.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = String(localized: "The purchase didn’t go through. You haven’t been charged.")
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
            await refresh()
            if !hasLifetime { message = String(localized: "No lifetime purchase found for this Apple Account.") }
        } catch {
            message = String(localized: "Couldn’t reach the App Store. Please try again.")
        }
    }

    private func setLifetime(_ owned: Bool) {
        guard owned != hasLifetime || OrielPrefs.suite.object(forKey: OrielPrefs.Key.lifetime) == nil else { return }
        hasLifetime = owned
        OrielPrefs.suite.set(owned, forKey: OrielPrefs.Key.lifetime)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
