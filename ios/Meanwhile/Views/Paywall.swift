import SwiftUI
import StoreKit
import MeanwhileKit

/// Paywall (REQ-PAY-001): yearly first and selected, then monthly and lifetime, the renewal terms,
/// links to the Terms of Use and the privacy policy, and "Restore purchases". Shown only when the user tries a premium action.
struct PaywallScreen: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String = Store.productIDs[0]
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: { Image(systemName: "xmark").font(.title3) }
                        .foregroundStyle(Theme.ink)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel(Text(verbatim: Copy.optional(Copy.Keys.cardNotNow) ?? Copy.text("onb.widget_later")))
                        .accessibilityIdentifier("pay.close")
                }
                Text(verbatim: Copy.text("pay.title")).font(.largeTitle.bold()).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: Copy.text("pay.body")).font(.title3).foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 12) {
                    ForEach(store.products, id: \.id) { product in
                        option(product)
                    }
                }
                Button {
                    Task { await buy() }
                } label: {
                    Text(verbatim: Copy.text("pay.cta"))
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.accent))
                }
                .disabled(busy || store.products.isEmpty)
                .accessibilityIdentifier("pay.cta")
                if let terms = Copy.optional(Copy.Keys.payTerms) {
                    Text(verbatim: terms).font(.footnote).foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Guideline 3.1.2: the Terms of Use (EULA) and the privacy policy, under the renewal terms.
                HStack(spacing: 20) {
                    Link(destination: AppConfig.termsOfUseURL) {
                        Text(verbatim: Copy.text("pay.terms_of_use"))
                    }
                    .accessibilityIdentifier("pay.terms_of_use")
                    Link(destination: AppConfig.privacyPolicyURL) {
                        Text(verbatim: Copy.text("set.privacy"))
                    }
                    .accessibilityIdentifier("pay.privacy")
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.ink)
                .underline()
                .frame(maxWidth: .infinity, minHeight: 44)
                Button {
                    Task {
                        busy = true
                        await store.restore()
                        busy = false
                        if store.isPremium { dismiss() }
                    }
                } label: {
                    Text(verbatim: Copy.text("pay.restore")).font(.body.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44)
                }
                .foregroundStyle(Theme.ink)
                .disabled(busy)
                .accessibilityIdentifier("pay.restore")
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 16)
        }
        .background(Theme.background.ignoresSafeArea())
        .task { if store.products.isEmpty { try? await store.loadProducts() } }
        .accessibilityIdentifier("paywall")
    }

    private func option(_ product: Product) -> some View {
        let isSelected = product.id == selected
        return Button { selected = product.id } label: {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: Self.name(product)).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink)
                Spacer()
                Text(verbatim: Self.priceLine(product)).font(.body).monospacedDigit().foregroundStyle(Theme.inkSecondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .strokeBorder(isSelected ? Theme.accent : Theme.hairline, lineWidth: isSelected ? 2.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("pay.option.\(product.id)")
    }

    static func name(_ product: Product) -> String {
        switch product.id {
        case "meanwhile.premium.yearly": return Copy.text("pay.yearly")
        case "meanwhile.premium.monthly": return Copy.text("pay.monthly")
        default: return Copy.text("pay.lifetime")
        }
    }

    static func priceLine(_ product: Product) -> String {
        let key: String
        switch product.subscription?.subscriptionPeriod.unit {
        case .year: key = Copy.Keys.payPerYear
        case .month: key = Copy.Keys.payPerMonth
        default: key = Copy.Keys.payOnce
        }
        return Copy.optional(key, ["price": product.displayPrice]) ?? product.displayPrice
    }

    private func buy() async {
        guard let product = store.products.first(where: { $0.id == selected }) else { return }
        busy = true
        defer { busy = false }
        if (try? await store.purchase(product)) == true { dismiss() }
    }
}
