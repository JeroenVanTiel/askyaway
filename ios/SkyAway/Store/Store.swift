import Foundation
import Observation
import StoreKit
import SkyAwayKit

/// StoreKit 2 purchases (REQ-PAY-001): three products, on-device `Transaction` verification only,
/// no server. The verified tier goes to the app model and to the app group for the widget.
@MainActor
@Observable
final class Store {
    /// Paywall order: yearly first (the default), then monthly and lifetime (spec §6.5).
    static let productIDs = ["askyaway.premium.yearly", "askyaway.premium.monthly", "askyaway.premium.lifetime"]

    private(set) var products: [Product] = []
    private(set) var isPremium: Bool
    /// A monthly or yearly subscription is active: Settings offers "Manage subscription" (REQ-SET-001).
    private(set) var hasActiveSubscription = false
    /// Called whenever the verified tier changes.
    @ObservationIgnored var onTierChange: ((Bool) -> Void)?
    /// Keeps the trial-end reminder in step with the entitlements; nil in tests that don't need it.
    @ObservationIgnored var trialReminder: TrialReminder?

    @ObservationIgnored private let defaults: UserDefaults
    /// Debug builds only: forces premium (seeded UI tests with three places).
    @ObservationIgnored private let forcePremium: Bool
    @ObservationIgnored private var updates: Task<Void, Never>?
    /// `AppStore.sync()` (may ask the user to sign in); replaced in tests.
    @ObservationIgnored private let sync: () async throws -> Void
    /// The clock entitlements are judged against; tests move it past an expiration date instead of
    /// waiting for StoreKitTest to deliver the expiry.
    @ObservationIgnored var now: () -> Date = Date.init
    /// How often and how far apart restore re-reads `currentEntitlements` after the sync.
    @ObservationIgnored private let restoreAttempts: Int
    @ObservationIgnored private let restoreInterval: Duration

    init(defaults: UserDefaults = AppSettings.shared.defaults, forcePremium: Bool = false,
         sync: @escaping () async throws -> Void = { try await AppStore.sync() },
         restoreAttempts: Int = 4, restoreInterval: Duration = .milliseconds(300)) {
        self.defaults = defaults
        self.forcePremium = forcePremium
        self.sync = sync
        self.restoreAttempts = restoreAttempts
        self.restoreInterval = restoreInterval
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

    /// What "Restore purchases" found, for the line Settings shows (set.restore_*).
    enum RestoreOutcome: Equatable {
        case restored, nothingFound, failed
    }

    /// "Restore purchases" (the paywall and Settings run this same code): syncs with the App Store,
    /// then re-reads the entitlements. A restored purchase can take a moment to appear in
    /// `currentEntitlements`, so it looks a few times before reporting nothing found.
    @discardableResult
    func restore() async -> RestoreOutcome {
        do {
            try await sync()
        } catch {
            await refreshEntitlements()
            return isPremium ? .restored : .failed
        }
        for attempt in 0..<max(restoreAttempts, 1) {
            if attempt > 0 { try? await Task.sleep(for: restoreInterval) }
            await refreshEntitlements()
            if isPremium { return .restored }
        }
        return .nothingFound
    }

    /// Premium while any verified, unrevoked, unexpired entitlement for our products exists.
    func refreshEntitlements() async {
        var entitlements: [Entitlement] = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result else { continue }
            var willAutoRenew = true
            if let status = await t.subscriptionStatus, case .verified(let renewal) = status.renewalInfo {
                willAutoRenew = renewal.willAutoRenew
            }
            entitlements.append(Entitlement(productID: t.productID,
                                            ownership: t.ownershipType == .familyShared ? .familyShared : .purchased,
                                            revocationDate: t.revocationDate, expirationDate: t.expirationDate,
                                            introductoryOffer: t.offerType == .introductory,
                                            willAutoRenew: willAutoRenew))
        }
        let now = now()
        hasActiveSubscription = Entitlement.activeSubscription(entitlements, now: now)
        set(premium: Entitlement.grantsPremium(entitlements, now: now) || forcePremium)
        await updateTrialReminder(Entitlement.renewingTrial(entitlements, now: now), now: now)
    }

    private func updateTrialReminder(_ trial: Entitlement?, now: Date) async {
        guard let trialReminder else { return }
        if trial != nil && products.isEmpty { try? await loadProducts() }
        let price = trial.flatMap { t in products.first { $0.id == t.productID }?.displayPrice }
        await trialReminder.update(trialEnd: trial?.expirationDate, price: price, now: now)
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
    /// Bought with the introductory offer (the free trial).
    var introductoryOffer = false
    /// False once the person turned off renewal (cancelled during the trial).
    var willAutoRenew = true

    /// The renewable products: only these have something to manage in the subscription sheet.
    static let subscriptionIDs: Set<String> = ["askyaway.premium.yearly", "askyaway.premium.monthly"]

    static func activeSubscription(_ entitlements: [Entitlement], now: Date) -> Bool {
        entitlements.contains { e in
            subscriptionIDs.contains(e.productID) && e.revocationDate == nil && (e.expirationDate.map { $0 > now } ?? false)
        }
    }

    /// The free trial that is running and will turn into a paid subscription, if any.
    static func renewingTrial(_ entitlements: [Entitlement], now: Date) -> Entitlement? {
        entitlements.first { e in
            e.introductoryOffer && e.willAutoRenew && subscriptionIDs.contains(e.productID) && e.revocationDate == nil
                && (e.expirationDate.map { $0 > now } ?? false)
        }
    }

    static func grantsPremium(_ entitlements: [Entitlement], now: Date) -> Bool {
        entitlements.contains { e in
            Store.productIDs.contains(e.productID) && e.revocationDate == nil && (e.expirationDate.map { $0 > now } ?? true)
        }
    }
}
