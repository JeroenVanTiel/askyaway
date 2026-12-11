// T111 (REQ-PLC-005, REQ-PLC-003): rename, reorder and delete places. Every delete goes through a
// confirmation that can be cancelled; deleting removes the place from the store, the widgets and the
// Control, its pending reminders and its moment history.
import XCTest
@testable import SkyAway
import SkyAwayKit

@MainActor
final class ManagePlacesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var cache: PlaceFileCache!
    private var center: InMemoryNotificationCenter!
    private var http: FixtureHTTP!
    private var model: AppModel!
    private let iso = ISO8601DateFormatter()

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")
        cache = PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        center = InMemoryNotificationCenter(status: .authorized)
        http = FixtureHTTP(files: [:])
        let store = PlaceStore(container: try PlaceStore.makeContainer(inMemory: true))
        model = AppModel(store: store, settings: AppSettings(defaults: defaults), cache: cache, http: http,
                         push: RecordingPushTransport(), notificationCenter: center)
        model.clock = { [iso] in iso.date(from: "2026-11-29T15:00:00Z")! }
        model.isPremium = true
        model.homeCity = PlaceCity(id: "2759794", name: "Amsterdam", admin1: "North Holland", country: "NL",
                                   lat: 52.37403, lon: 4.88969, tz: "Europe/Amsterdam")
    }

    private func fixtureCity(_ name: String) throws -> PlaceCity {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/\(name).json"))
        try cache.store(file, fetchedAt: file.generatedAt)
        let c = file.city
        return PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country, lat: c.lat, lon: c.lon, tz: c.tz)
    }

    @discardableResult
    private func add(_ name: String, _ fixture: String) async throws -> Place {
        let place = try model.addPlace(name: name, city: try fixtureCity(fixture))
        await model.settle()
        return place
    }

    private func widgetPlaces() throws -> [WidgetPlace] {
        try WidgetPlaces.all(in: model.store.container)
    }

    // MARK: Delete

    func testDeleteRemovesThePlaceItsRemindersAndItsMomentHistory() async throws {
        let mama = try await add("Mama", "cebu")
        let lena = try await add("Lena", "krakow")
        try model.setAwakeReminder(true, for: mama)
        await model.settle()
        _ = await model.handlePush(userInfo: ["v": "1", "city_id": mama.cityId, "moment_id": "storm-1", "type": "storm",
                                              "severity": "normal"])
        let mamaID = mama.id.uuidString
        XCTAssertFalse(center.pending.keys.filter { $0.contains(mamaID) }.isEmpty, "awake reminders were scheduled")
        XCTAssertFalse(model.moments.ledger.records.filter { $0.placeId == mamaID }.isEmpty, "the moment was recorded")

        model.requestDeletion(of: mama)
        try model.confirmDeletion()
        await model.settle()

        XCTAssertEqual(model.places.map(\.name), ["Lena"])
        XCTAssertEqual(try model.store.places().map(\.name), ["Lena"])
        XCTAssertTrue(center.pending.keys.filter { $0.contains(mamaID) }.isEmpty, "no pending notification for Mama")
        XCTAssertTrue(model.moments.ledger.records.filter { $0.placeId == mamaID }.isEmpty, "no moment history for Mama")
        XCTAssertNil(model.pendingDeletion)
        XCTAssertEqual(model.places.first?.id, lena.id)
    }

    func testWidgetsAndTheControlFallBackToTheFirstRemainingPlaceThenTheEmptyState() async throws {
        let mama = try await add("Mama", "cebu")
        let lena = try await add("Lena", "krakow")
        let widgetChoseMama = mama.id.uuidString
        model.requestDeletion(of: mama)
        try model.confirmDeletion()
        XCTAssertEqual(try WidgetPlaces.resolve(id: widgetChoseMama, in: model.store.container)?.id, lena.id.uuidString)
        XCTAssertEqual(try widgetPlaces().map(\.name), ["Lena"], "the widget and Control pickers list what remains")

        model.requestDeletion(of: lena)
        try model.confirmDeletion()
        XCTAssertNil(try WidgetPlaces.resolve(id: widgetChoseMama, in: model.store.container), "empty state")
    }

    func testCancellingTheConfirmationChangesNothing() async throws {
        let mama = try await add("Mama", "cebu")
        model.requestDeletion(of: mama)
        XCTAssertEqual(model.pendingDeletion?.id, mama.id)
        model.cancelDeletion()
        XCTAssertNil(model.pendingDeletion)
        XCTAssertEqual(model.places.map(\.name), ["Mama"])
        XCTAssertEqual(try model.store.places().count, 1)
        XCTAssertThrowsError(try model.confirmDeletion(), "nothing is pending after a cancel") { error in
            XCTAssertEqual(error as? ManagePlacesError, .nothingToDelete)
        }
        XCTAssertEqual(model.places.count, 1)
    }

    func testDeletingTheLivePlaceOnFreeMakesTheOldestRemainingPlaceLive() async throws {
        let mama = try await add("Mama", "cebu")
        let lena = try await add("Lena", "krakow")
        let ole = try await add("Ole", "tromso-polar-night")
        let tom = try await add("Tom", "cebu")
        model.isPremium = false
        XCTAssertFalse(model.isLocked(mama))
        XCTAssertFalse(model.isLocked(lena))
        XCTAssertTrue(model.isLocked(ole))
        XCTAssertTrue(model.isLocked(tom))

        model.requestDeletion(of: mama)
        try model.confirmDeletion()

        XCTAssertFalse(model.isLocked(lena))
        XCTAssertFalse(model.isLocked(ole), "Ole is now one of the two oldest places")
        XCTAssertTrue(model.isLocked(tom))
        XCTAssertEqual(try model.store.places().count, 3, "locked places are kept")
    }

    func testDeletingTheOnlyPlaceReturnsToOnboarding() async throws {
        let mama = try await add("Mama", "cebu")
        model.showWidgetPrompt = false
        XCTAssertFalse(model.showsOnboarding)
        model.requestDeletion(of: mama)
        try model.confirmDeletion()
        XCTAssertTrue(model.places.isEmpty)
        XCTAssertTrue(model.showsOnboarding)
    }

    // MARK: Rename and reorder

    func testRenameShowsEverywhereWithoutANetworkRequest() async throws {
        let mama = try await add("Mama", "cebu")
        let before = http.requests.count
        try model.rename(mama, to: "  Oma  ")
        await model.settle()
        XCTAssertEqual(http.requests.count, before, "renaming is local only")
        XCTAssertEqual(model.places.first?.name, "Oma")
        XCTAssertEqual(model.panelModel(for: mama, now: model.clock()).name, "Oma")
        XCTAssertEqual(try widgetPlaces().first?.name, "Oma")

        try model.setAwakeReminder(true, for: mama)
        await model.settle()
        let scheduled = center.pending.values.filter { $0.id.hasPrefix("awake.\(mama.id.uuidString).") }
        XCTAssertFalse(scheduled.isEmpty)
        XCTAssertTrue(scheduled.allSatisfy { $0.title == "Oma" }, "notifications scheduled after the change use the new name")
    }

    func testAnEmptyNameIsIgnored() async throws {
        let mama = try await add("Mama", "cebu")
        try model.rename(mama, to: "   ")
        XCTAssertEqual(model.places.first?.name, "Mama")
    }

    func testReorderUpdatesTheListAndThePickers() async throws {
        try await add("Mama", "cebu")
        try await add("Lena", "krakow")
        try await add("Ole", "tromso-polar-night")
        try model.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(model.places.map(\.name), ["Ole", "Mama", "Lena"])
        XCTAssertEqual(try widgetPlaces().map(\.name), ["Ole", "Mama", "Lena"], "widget and Control place pickers")
    }
}
