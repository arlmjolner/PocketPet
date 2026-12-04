import SwiftUI
import StoreKit
import OrielDesign

/// The lifetime offer. Shown only when someone taps something that needs it (a locked
/// companion, a fixed window), never as a gate in front of the app.
struct UnlockView: View {
    @Environment(Purchases.self) private var purchases
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    OrielWindow(sky: .dusk, width: 168) {
                        HStack(alignment: .bottom, spacing: 6) {
                            ForEach(CompanionShape.allCases, id: \.self) { shape in
                                CompanionView(shape: shape).frame(width: 26, height: 24).allowsHitTesting(false)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .accessibilityHidden(true)

                    Text("Keep Oriel for life.").font(.orielHeadline(32)).padding(.top, 28)
                    Text("Oriel is free and unlimited. If it helps, one payment adds a little more and keeps it going.")
                        .font(.orielBody).foregroundStyle(Color.orielInkSecondary).padding(.top, 8)

                    VStack(alignment: .leading, spacing: 0) {
                        GroupRule()
                        perk("pawprint", "All four companions", "The drop and the cloud join the blob and the pebble.")
                        Divider().overlay(Color.orielRule)
                        perk("sun.horizon", "Your window, your sky", "Keep a morning, dusk or night window in widgets and on the Lock Screen.")
                        Divider().overlay(Color.orielRule)
                        perk("lock.icloud", "Cloud brains when they arrive", "Private Cloud Compute for longer documents, in a future update.")
                        GroupRule()
                    }
                    .padding(.top, 24)

                    if let message = purchases.message {
                        Text(message).font(.orielCaption).padding(.top, 16)
                    }
                }
                .padding(.horizontal, OrielSpace.margin)
            }
            .background(Color.orielWall)
            .safeAreaInset(edge: .bottom) { footer }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Not now") { dismiss() } }
            }
            .onChange(of: purchases.hasLifetime) { _, owned in if owned { dismiss() } }
            .onDisappear { purchases.message = nil }
        }
    }

    private func perk(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: symbol).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.orielBodyStrong)
                Text(detail).font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            }
        }
        .padding(.vertical, OrielSpace.row)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                Task { await purchases.buy() }
            } label: {
                if purchases.isPurchasing {
                    ProgressView().tint(Color.orielWall)
                } else if let product = purchases.product {
                    Text("Unlock for \(product.displayPrice)")
                } else {
                    Text("Loading price…")
                }
            }
            .buttonStyle(.orielPrimary)
            .disabled(purchases.product == nil || purchases.isPurchasing)

            Text("One payment. No subscription. Shared with your family.")
                .font(.orielCaption).foregroundStyle(Color.orielInkSecondary)
            Button("Restore purchase") { Task { await purchases.restore() } }
                .font(.orielCaption).foregroundStyle(Color.orielInk).frame(minHeight: 44)
        }
        .padding(.horizontal, OrielSpace.margin)
        .padding(.vertical, 12)
        .background(Color.orielWall)
    }
}
