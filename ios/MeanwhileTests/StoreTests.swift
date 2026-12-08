// T079 (REQ-PAY-001, REQ-PLC-003): StoreKit configuration-file tests for the three products,
// purchase, restore and expiry, plus the free-tier place limit and the downgrade lock state.
import StoreKit
import SwiftData
import StoreKitTest
import XCTest
@testable import Meanwhile
import MeanwhileKit

@MainActor
final class StoreTests: XCTestCase {
    private var session: SKTestSession!
    private var defaults: UserDefaults!
    private var store: Store!

    override func setUp() async throws {
        session = try SKTestSession(contentsOf: TestRepo.url("ios/Meanwhile/Meanwhile.storekit"))
        session.disableDialogs = true
        session.resetToDefaultState()
        session.clearTransactions()
        defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")
        store = Store(defaults: defaults)
        try await store.loadProducts()
    }

    override func tearDown() async throws {
        session.clearTransactions()
    }

    func testThreeProductsAtTheSpecPricesYearlyFirst() {
        XCTAssertEqual(store.products.map(\.id),
                       ["meanwhile.premium.yearly", "meanwhile.premium.monthly", "meanwhile.premium.lifetime"])
        XCTAssertEqual(store.products.map(\.price), [Decimal(string: "19.99")!, Decimal(string: "2.99")!, Decimal(string: "49.99")!])
        XCTAssertEqual(store.products.map(\.type), [.autoRenewable, .autoRenewable, .nonConsumable])
        XCTAssertEqual(store.products[0].subscription?.subscriptionPeriod.unit, .year)
        XCTAssertEqual(store.products[1].subscription?.subscriptionPeriod.unit, .month)
        XCTAssertEqual(store.products.first?.priceFormatStyle.currencyCode, "EUR")
    }

    func testFreeUntilPurchase() async {
        await store.refreshEntitlements()
        XCTAssertFalse(store.isPremium)
        XCTAssertFalse(AppGroupTierProvider(defaults: defaults).isPremium)
    }

    /// Purchases are simulated with the test session (`Product.purchase()` needs the app's UI scene,
    /// which a unit test does not have); the store then verifies the resulting transaction.
    private func buy(_ id: String) async throws {
        try await session.buyProduct(identifier: id)
        await store.refreshEntitlements()
    }

    func testYearlyPurchaseUnlocksPremiumAndSharesItWithTheWidget() async throws {
        try await buy("meanwhile.premium.yearly")
        XCTAssertTrue(store.isPremium)
        XCTAssertTrue(AppGroupTierProvider(defaults: defaults).isPremium)
    }

    func testLifetimePurchaseUnlocksPremium() async throws {
        try await buy("meanwhile.premium.lifetime")
        XCTAssertTrue(store.isPremium)
    }

    func testExpiryDowngradesToFree() async throws {
        try await buy("meanwhile.premium.monthly")
        XCTAssertTrue(store.isPremium)
        // Stop the renewal first, or a long test run can renew the subscription before the expiry lands.
        for transaction in session.allTransactions() where transaction.productIdentifier == "meanwhile.premium.monthly" {
            try session.disableAutoRenewForTransaction(identifier: transaction.identifier)
        }
        try session.expireSubscription(productIdentifier: "meanwhile.premium.monthly")
        for _ in 0..<100 where store.isPremium { // the expiry reaches currentEntitlements shortly after
            try await Task.sleep(for: .milliseconds(100))
            await store.refreshEntitlements()
        }
        XCTAssertFalse(store.isPremium)
        XCTAssertFalse(AppGroupTierProvider(defaults: defaults).isPremium)
    }

    func testRestoreFindsAPurchaseMadeElsewhere() async throws {
        try await session.buyProduct(identifier: "meanwhile.premium.lifetime")
        var synced = false
        let fresh = Store(defaults: defaults, sync: { synced = true })
        XCTAssertFalse(fresh.isPremium)
        await fresh.restore()
        XCTAssertTrue(synced, "restore asks the App Store to sync")
        XCTAssertTrue(fresh.isPremium)
    }

    func testTierChangeReachesTheAppModel() async throws {
        let model = AppModel(store: PlaceStore(container: try PlaceStore.makeContainer(inMemory: true)),
                             settings: AppSettings(defaults: defaults),
                             cache: PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)),
                             http: nil)
        store.onTierChange = { model.isPremium = $0 }
        try await buy("meanwhile.premium.yearly")
        XCTAssertTrue(model.isPremium)
    }
}

/// REQ-PLC-003: one place on free; a downgrade keeps every place but only the first-created is live.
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

    func testSecondPlaceOnFreeShowsThePaywallAndCreatesNothing() throws {
        model.isPremium = false
        _ = try model.addPlace(name: "Mama", city: cebu)
        XCTAssertFalse(model.canAddPlace)
        XCTAssertThrowsError(try model.addPlace(name: "Lena", city: krakow)) {
            XCTAssertEqual($0 as? PlaceLimit, .premiumRequired)
        }
        XCTAssertEqual(model.places.map(\.name), ["Mama"])
        XCTAssertEqual(try model.store.places().count, 1)
    }

    func testPremiumHasNoLimit() throws {
        model.isPremium = true
        for (name, city) in [("Mama", cebu), ("Lena", krakow), ("Opa", tromso)] { _ = try model.addPlace(name: name, city: city) }
        XCTAssertEqual(model.places.count, 3)
        XCTAssertTrue(model.places.allSatisfy { !model.isLocked($0) })
    }

    func testDowngradeKeepsPlacesAndLocksAllButTheFirstCreated() throws {
        model.isPremium = true
        _ = try model.addPlace(name: "Mama", city: cebu)
        _ = try model.addPlace(name: "Lena", city: krakow)
        _ = try model.addPlace(name: "Opa", city: tromso)
        try model.move(fromOffsets: IndexSet(integer: 0), toOffset: 3) // Mama last in the list, still first created
        model.isPremium = false
        XCTAssertEqual(model.places.count, 3, "nothing is deleted")
        let live = model.places.filter { !model.isLocked($0) }
        XCTAssertEqual(live.map(\.name), ["Mama"])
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
