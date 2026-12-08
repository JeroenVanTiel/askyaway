import Foundation
import Observation
import StoreKit
import MeanwhileKit

/// StoreKit 2 purchases (REQ-PAY-001): three products, on-device `Transaction` verification only,
/// no server. The verified tier goes to the app model and to the app group for the widget.
@MainActor
@Observable
final class Store {
    /// Paywall order: yearly first (the default), then monthly and lifetime (spec §6.5).
    static let productIDs = ["meanwhile.premium.yearly", "meanwhile.premium.monthly", "meanwhile.premium.lifetime"]

    private(set) var products: [Product] = []
    private(set) var isPremium: Bool
    /// Called whenever the verified tier changes.
    @ObservationIgnored var onTierChange: ((Bool) -> Void)?

    @ObservationIgnored private let defaults: UserDefaults
    /// Debug builds only: forces premium (seeded UI tests with three places).
    @ObservationIgnored private let forcePremium: Bool
    @ObservationIgnored private var updates: Task<Void, Never>?
    /// `AppStore.sync()` (may ask the user to sign in); replaced in tests.
    @ObservationIgnored private let sync: () async throws -> Void

    init(defaults: UserDefaults = AppSettings.shared.defaults, forcePremium: Bool = false,
         sync: @escaping () async throws -> Void = { try await AppStore.sync() }) {
        self.defaults = defaults
        self.forcePremium = forcePremium
        self.sync = sync
        // Last verified tier until StoreKit answers, so a premium user never sees a flash of locks.
        isPremium = forcePremium || AppGroupTierProvider(defaults: defaults).isPremium
    }

    func loadProducts() async throws {
        let loaded = try await Product.products(for: Self.productIDs)
        products = Self.productIDs.compactMap { id in loaded.first { $0.id == id } }
    }

    /// - Returns: true when the purchase completed and verified (false when cancelled or pending).
    @discardableResult
    func purchase(_ product: Product) async throws -> Bool {
        switch try await product.purchase() {
        case .success(let result):
            guard case .verified(let transaction) = result else { return false }
            await transaction.finish()
            await refreshEntitlements()
            return true
        case .userCancelled, .pending:
            return false
        @unknown default:
            return false
        }
    }

    /// "Restore purchases": syncs with the App Store, then re-reads the entitlements.
    func restore() async {
        try? await sync()
        await refreshEntitlements()
    }

    /// Premium while any verified, unrevoked, unexpired entitlement for our products exists.
    func refreshEntitlements() async {
        var entitlements: [Entitlement] = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result else { continue }
            entitlements.append(Entitlement(productID: t.productID,
                                            ownership: t.ownershipType == .familyShared ? .familyShared : .purchased,
                                            revocationDate: t.revocationDate, expirationDate: t.expirationDate))
        }
        set(premium: Entitlement.grantsPremium(entitlements, now: Date()) || forcePremium)
    }

    /// Follows renewals, refunds and purchases made elsewhere while the app runs.
    func startObserving() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refreshEntitlements()
            }
        }
    }

    private func set(premium: Bool) {
        let changed = premium != AppGroupTierProvider(defaults: defaults).isPremium
        isPremium = premium
        AppGroupTierProvider.write(premium, to: defaults)
        onTierChange?(premium)
        if changed { WidgetReloader.placesOrDataChanged() }
    }
}

/// The facts the store reads from one verified transaction (REQ-PAY-001, REQ-PAY-003). A family-shared
/// entitlement unlocks premium exactly like a purchase; revoked or expired ones never do.
struct Entitlement: Equatable {
    enum Ownership: Equatable { case purchased, familyShared }

    var productID: String
    var ownership: Ownership
    var revocationDate: Date?
    var expirationDate: Date?

    static func grantsPremium(_ entitlements: [Entitlement], now: Date) -> Bool {
        entitlements.contains { e in
            Store.productIDs.contains(e.productID) && e.revocationDate == nil && (e.expirationDate.map { $0 > now } ?? true)
        }
    }
}
