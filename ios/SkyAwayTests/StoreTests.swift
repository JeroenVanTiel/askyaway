// T079 (REQ-PAY-001, REQ-PLC-003): StoreKit configuration-file tests for the three products,
// purchase, restore and expiry, plus the free-tier place limit and the downgrade lock state.
import StoreKit
import SwiftData
import StoreKitTest
import XCTest
@testable import SkyAway
import SkyAwayKit

@MainActor
final class StoreTests: XCTestCase {
    private var session: SKTestSession!
    private var defaults: UserDefaults!
    private var store: Store!
    /// Restore in tests looks for up to 10 s (production: 4 × 300 ms), since StoreKitTest sometimes
    /// takes seconds to show a purchase to a second Store.
    static let patientAttempts = 50

    override func setUp() async throws {
        session = try SKTestSession(contentsOf: TestRepo.url("ios/SkyAway/SkyAway.storekit"))
        session.disableDialogs = true
        session.resetToDefaultState()
        session.clearTransactions()
        try await waitUntilCleared()
        defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")
        store = Store(defaults: defaults)
        try await store.loadProducts()
    }

    override func tearDown() async throws {
        session.clearTransactions()
    }

    func testThreeProductsAtTheSpecPricesYearlyFirst() {
        XCTAssertEqual(store.products.map(\.id),
                       ["askyaway.premium.yearly", "askyaway.premium.monthly", "askyaway.premium.lifetime"])
        guard store.products.count == 3 else { return } // already failed above; don't crash on [1]
        XCTAssertEqual(store.products.map(\.price), [Decimal(string: "9.99")!, Decimal(string: "1.49")!, Decimal(string: "24.99")!])
        XCTAssertEqual(store.products.map(\.type), [.autoRenewable, .autoRenewable, .nonConsumable])
        XCTAssertEqual(store.products[0].subscription?.subscriptionPeriod.unit, .year)
        XCTAssertEqual(store.products[1].subscription?.subscriptionPeriod.unit, .month)
        XCTAssertEqual(store.products.first?.priceFormatStyle.currencyCode, "EUR")
    }

    /// Spec §6.5: a 14-day free trial on yearly only; monthly and lifetime have none.
    func testFourteenDayFreeTrialOnYearlyOnly() async {
        guard store.products.count == 3 else { return XCTFail("products not loaded") }
        let offer = store.products[0].subscription?.introductoryOffer
        XCTAssertEqual(offer?.paymentMode, .freeTrial)
        XCTAssertEqual(offer.flatMap { PaywallScreen.trialDays(unit: $0.period.unit, value: $0.period.value, periods: $0.periodCount) }, 14)
        XCTAssertNil(store.products[1].subscription?.introductoryOffer)
        let days = await PaywallScreen.trialDays(store.products[0])
        XCTAssertEqual(days, 14, "a new customer can get the trial")
    }

    func testFreeUntilPurchase() async {
        await store.refreshEntitlements()
        XCTAssertFalse(store.isPremium)
        XCTAssertFalse(AppGroupTierProvider(defaults: defaults).isPremium)
    }

    /// Purchases are simulated with the test session (`Product.purchase()` needs the app's UI scene,
    /// which a unit test does not have); the store then verifies the resulting transaction.
    /// `clearTransactions()` can land late under load and wipe the next test's purchase, so wait
    /// (up to 10 s) until the local store really has no transactions left before the test starts.
    private func waitUntilCleared() async throws {
        for _ in 0..<100 {
            var any = false
            for await _ in Transaction.all { any = true; break }
            if !any { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("StoreKitTest did not clear its transactions within 10 s")
    }

    private func buy(_ id: String) async throws {
        try await session.buyProduct(identifier: id)
        try await waitForPremium(store)
    }

    func testYearlyPurchaseUnlocksPremiumAndSharesItWithTheWidget() async throws {
        try await buy("askyaway.premium.yearly")
        XCTAssertTrue(store.isPremium)
        XCTAssertTrue(AppGroupTierProvider(defaults: defaults).isPremium)
    }

    func testLifetimePurchaseUnlocksPremium() async throws {
        try await buy("askyaway.premium.lifetime")
        XCTAssertTrue(store.isPremium)
    }

    /// The monthly subscription's expiration date as StoreKit reports it right after the purchase.
    private func monthlyExpiration() async throws -> Date {
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == "askyaway.premium.monthly", let date = t.expirationDate {
                return date
            }
        }
        struct NoMonthlyEntitlement: Error {}
        throw NoMonthlyEntitlement() // fails the test: buy() already saw the entitlement
    }

    /// Expiry is driven by the clock, not by waiting for StoreKitTest to deliver
    /// `expireSubscription` (that propagation is what made this test flaky, also on CI): the store is
    /// asked about the moment just after the real expiration date of the purchased subscription.
    private func expireMonthly() async throws {
        let expiration = try await monthlyExpiration()
        XCTAssertGreaterThan(expiration, Date(), "a fresh purchase is still running")
        store.now = { expiration.addingTimeInterval(1) }
        await store.refreshEntitlements()
    }

    func testExpiryDowngradesToFree() async throws {
        try await buy("askyaway.premium.monthly")
        XCTAssertTrue(store.isPremium)
        try await expireMonthly()
        XCTAssertFalse(store.isPremium)
        XCTAssertFalse(AppGroupTierProvider(defaults: defaults).isPremium)
        // Just before the end it was still premium: the boundary is the expiration date itself.
        let expiration = try await monthlyExpiration()
        store.now = { expiration.addingTimeInterval(-1) }
        await store.refreshEntitlements()
        XCTAssertTrue(store.isPremium)
    }

    func testRestoreFindsAPurchaseMadeElsewhere() async throws {
        // `buy` waits until the purchase is in currentEntitlements; `fresh` has not seen it.
        try await buy("askyaway.premium.lifetime")
        var synced = false
        // Its own defaults: `store` already wrote the tier to the shared ones.
        let fresh = Store(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!, sync: { synced = true },
                          restoreAttempts: Self.patientAttempts, restoreInterval: .milliseconds(200))
        XCTAssertFalse(fresh.isPremium)
        await fresh.restore()
        XCTAssertTrue(synced, "restore asks the App Store to sync")
        try await waitForPremium(fresh)
        XCTAssertTrue(fresh.isPremium)
    }

    // T114 (REQ-SET-001): Settings runs the same restore as the paywall and reports the outcome.

    func testRestoreReportsWhatItFound() async throws {
        try await buy("askyaway.premium.lifetime")
        let fresh = Store(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!, sync: {},
                          restoreAttempts: Self.patientAttempts, restoreInterval: .milliseconds(200))
        XCTAssertFalse(fresh.isPremium)
        let outcome = await fresh.restore()
        XCTAssertEqual(outcome, .restored)
        XCTAssertTrue(fresh.isPremium)
    }

    func testRestoreWithNothingToRestoreSaysSo() async throws {
        let fresh = Store(defaults: defaults, sync: {})
        let outcome = await fresh.restore()
        XCTAssertEqual(outcome, .nothingFound)
        XCTAssertFalse(fresh.isPremium)
    }

    func testRestoreThatCannotReachTheAppStoreFails() async throws {
        struct Offline: Error {}
        let fresh = Store(defaults: defaults, sync: { throw Offline() })
        let outcome = await fresh.restore()
        XCTAssertEqual(outcome, .failed)
    }

    func testManageSubscriptionOnlyWhileASubscriptionIsActive() async throws {
        XCTAssertFalse(store.hasActiveSubscription)
        try await buy("askyaway.premium.monthly")
        XCTAssertTrue(store.hasActiveSubscription)
        try await expireMonthly()
        XCTAssertFalse(store.hasActiveSubscription, "hidden again once the subscription ends")
    }

    func testLifetimeIsNotASubscription() {
        // Entitlement facts, not a second StoreKit lifetime purchase: two back-to-back lifetime buys
        // in one test session make the second one reach currentEntitlements unreliably.
        let now = Date()
        let lifetime = Entitlement(productID: "askyaway.premium.lifetime", ownership: .purchased,
                                   revocationDate: nil, expirationDate: nil)
        XCTAssertTrue(Entitlement.grantsPremium([lifetime], now: now))
        XCTAssertFalse(Entitlement.activeSubscription([lifetime], now: now), "nothing to manage for a one-time purchase")
        let yearly = Entitlement(productID: "askyaway.premium.yearly", ownership: .familyShared,
                                 revocationDate: nil, expirationDate: now.addingTimeInterval(86400))
        XCTAssertTrue(Entitlement.activeSubscription([lifetime, yearly], now: now))
        let revoked = Entitlement(productID: "askyaway.premium.monthly", ownership: .purchased,
                                  revocationDate: now, expirationDate: now.addingTimeInterval(86400))
        XCTAssertFalse(Entitlement.activeSubscription([revoked], now: now))
    }

    func testTierChangeReachesTheAppModel() async throws {
        let model = AppModel(store: PlaceStore(container: try PlaceStore.makeContainer(inMemory: true)),
                             settings: AppSettings(defaults: defaults),
                             cache: PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)),
                             http: nil)
        store.onTierChange = { model.isPremium = $0 }
        try await buy("askyaway.premium.yearly")
        XCTAssertTrue(model.isPremium)
    }
}

/// REQ-PLC-003: two places on free; a downgrade keeps every place but only the two first-created are live.
@MainActor
final class PlaceLimitTests: XCTestCase {
    private var container: ModelContainerHolder!
    private var model: AppModel!
    let cebu = PlaceCity(id: "1717512", name: "Cebu City", admin1: nil, country: "PH", lat: 10.3, lon: 123.9, tz: "Asia/Manila")
    let krakow = PlaceCity(id: "3094802", name: "Kraków", admin1: nil, country: "PL", lat: 50.1, lon: 19.9, tz: "Europe/Warsaw")
    let tromso = PlaceCity(id: "3133880", name: "Tromsø", admin1: nil, country: "NO", lat: 69.6, lon: 18.9, tz: "Europe/Oslo")

    override func setUp() async throws {
        container = try ModelContainerHolder()
        model = AppModel(store: PlaceStore(container: container.container),
                         settings: AppSettings(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!),
                         cache: PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)),
                         http: nil)
    }

    func testThirdPlaceOnFreeShowsThePaywallAndCreatesNothing() throws {
        model.isPremium = false
        _ = try model.addPlace(name: "Mama", city: cebu)
        XCTAssertTrue(model.canAddPlace, "two places are free")
        _ = try model.addPlace(name: "Lena", city: krakow)
        XCTAssertFalse(model.canAddPlace)
        XCTAssertThrowsError(try model.addPlace(name: "Opa", city: tromso)) {
            XCTAssertEqual($0 as? PlaceLimit, .premiumRequired)
        }
        XCTAssertEqual(model.places.map(\.name), ["Mama", "Lena"])
        XCTAssertEqual(try model.store.places().count, 2)
        XCTAssertTrue(model.places.allSatisfy { !model.isLocked($0) })
    }

    func testPremiumHasNoLimit() throws {
        model.isPremium = true
        for (name, city) in [("Mama", cebu), ("Lena", krakow), ("Opa", tromso)] { _ = try model.addPlace(name: name, city: city) }
        XCTAssertEqual(model.places.count, 3)
        XCTAssertTrue(model.places.allSatisfy { !model.isLocked($0) })
    }

    func testDowngradeKeepsPlacesAndLocksAllButTheTwoFirstCreated() throws {
        model.isPremium = true
        _ = try model.addPlace(name: "Mama", city: cebu)
        _ = try model.addPlace(name: "Lena", city: krakow)
        _ = try model.addPlace(name: "Opa", city: tromso)
        try model.move(fromOffsets: IndexSet(integer: 0), toOffset: 3) // Mama last in the list, still first created
        model.isPremium = false
        XCTAssertEqual(model.places.count, 3, "nothing is deleted")
        let live = model.places.filter { !model.isLocked($0) }
        XCTAssertEqual(Set(live.map(\.name)), ["Mama", "Lena"])
        XCTAssertTrue(model.isLocked(try XCTUnwrap(model.places.first { $0.name == "Opa" })))
        model.isPremium = true
        XCTAssertTrue(model.places.allSatisfy { !model.isLocked($0) })
    }
}

/// Keeps an in-memory SwiftData container alive for the test's lifetime.
@MainActor
final class ModelContainerHolder {
    let container: ModelContainer
    init() throws { container = try PlaceStore.makeContainer(inMemory: true) }
}

/// T109 (REQ-PAY-003): Family Sharing on for all three products; a family-shared entitlement unlocks
/// premium exactly like a purchase; revoking it returns to free with the REQ-PLC-003 lock state.
/// SKTestSession cannot create a family-shared transaction, so the ownership rule is tested on the
/// entitlement facts the store reads from each verified transaction.
@MainActor
final class FamilySharingTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var session: SKTestSession!

    override func setUp() async throws {
        session = try SKTestSession(contentsOf: TestRepo.url("ios/SkyAway/SkyAway.storekit"))
        session.disableDialogs = true
        session.resetToDefaultState()
        session.clearTransactions()
    }

    override func tearDown() async throws {
        session.clearTransactions()
        session.resetToDefaultState()
    }

    func testAllThreeProductsAreFamilyShareableInTheConfiguration() throws {
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: TestRepo.data("ios/SkyAway/SkyAway.storekit")) as? [String: Any])
        var flags: [String: Bool] = [:]
        for product in json["products"] as? [[String: Any]] ?? [] {
            flags[product["productID"] as! String] = product["familyShareable"] as? Bool
        }
        for group in json["subscriptionGroups"] as? [[String: Any]] ?? [] {
            for sub in group["subscriptions"] as? [[String: Any]] ?? [] {
                flags[sub["productID"] as! String] = sub["familyShareable"] as? Bool
            }
        }
        XCTAssertEqual(flags, Dictionary(uniqueKeysWithValues: Store.productIDs.map { ($0, true) }))
    }

    func testProductsReportFamilySharing() async throws {
        let store = Store(defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
        try await store.loadProducts()
        XCTAssertEqual(store.products.count, 3)
        XCTAssertTrue(store.products.allSatisfy(\.isFamilyShareable))
    }

    func testFamilySharedEntitlementGrantsPremiumLikeAPurchase() {
        for id in Store.productIDs {
            let shared = Entitlement(productID: id, ownership: .familyShared, revocationDate: nil,
                                     expirationDate: id.hasSuffix("lifetime") ? nil : now.addingTimeInterval(86400))
            XCTAssertTrue(Entitlement.grantsPremium([shared], now: now), id)
        }
    }

    func testRevokedOrExpiredOrForeignEntitlementsDoNot() {
        let revoked = Entitlement(productID: "askyaway.premium.yearly", ownership: .familyShared,
                                  revocationDate: now.addingTimeInterval(-60), expirationDate: now.addingTimeInterval(86400))
        let expired = Entitlement(productID: "askyaway.premium.monthly", ownership: .familyShared,
                                  revocationDate: nil, expirationDate: now.addingTimeInterval(-1))
        let foreign = Entitlement(productID: "other.product", ownership: .purchased, revocationDate: nil, expirationDate: nil)
        XCTAssertFalse(Entitlement.grantsPremium([revoked, expired, foreign], now: now))
        XCTAssertFalse(Entitlement.grantsPremium([], now: now))
    }

    func testRevocationReturnsToFreeWithTheLockState() async throws {
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let store = Store(defaults: defaults)
        let holder = try ModelContainerHolder()
        let model = AppModel(store: PlaceStore(container: holder.container), settings: AppSettings(defaults: defaults),
                             cache: PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)),
                             http: nil)
        store.onTierChange = { model.isPremium = $0 }

        try await session.buyProduct(identifier: "askyaway.premium.yearly")
        try await waitForPremium(store)
        XCTAssertTrue(model.isPremium)
        let cities = [("Mama", "1717512", "Asia/Manila"), ("Lena", "3094802", "Europe/Warsaw"), ("Opa", "3133880", "Europe/Oslo")]
        for (name, id, tz) in cities {
            _ = try model.addPlace(name: name, city: PlaceCity(id: id, name: name, admin1: nil, country: "XX", lat: 0, lon: 0, tz: tz))
        }

        let transaction = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == "askyaway.premium.yearly" })
        try session.refundTransaction(identifier: transaction.identifier)
        for _ in 0..<100 where store.isPremium {
            try await Task.sleep(for: .milliseconds(100))
            await store.refreshEntitlements()
        }
        XCTAssertFalse(store.isPremium)
        XCTAssertFalse(model.isPremium)
        XCTAssertEqual(model.places.count, 3, "nothing is deleted")
        XCTAssertEqual(Set(model.places.filter { !model.isLocked($0) }.map(\.name)), ["Mama", "Lena"])
        await model.settle()
    }
}

/// A purchase made through the test session can take a moment to reach `currentEntitlements`.
@MainActor
/// Waits up to 10 s for StoreKitTest to deliver a purchase to `currentEntitlements`, and fails here,
/// not in a later assert, when it never arrives.
func waitForPremium(_ store: Store, _ expected: Bool = true,
                    file: StaticString = #filePath, line: UInt = #line) async throws {
    await store.refreshEntitlements()
    for _ in 0..<100 where store.isPremium != expected {
        try await Task.sleep(for: .milliseconds(100))
        await store.refreshEntitlements()
    }
    XCTAssertEqual(store.isPremium, expected, "StoreKitTest did not deliver the entitlement within 10 s", file: file, line: line)
}
