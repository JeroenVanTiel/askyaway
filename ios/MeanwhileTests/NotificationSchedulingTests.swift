// T076: important-day reminders are scheduled from the place files and replaced on refresh.
// T077: notification permission is asked only when a moment or reminder is ready (REQ-MOM-004).
import XCTest
@testable import Meanwhile
import MeanwhileKit

@MainActor
final class NotificationSchedulingTests: XCTestCase {
    private var defaults: UserDefaults!
    private var cache: PlaceFileCache!
    private var center: InMemoryNotificationCenter!
    private var model: AppModel!
    private let iso = ISO8601DateFormatter()

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")
        cache = PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        center = InMemoryNotificationCenter(status: .notDetermined)
        let store = PlaceStore(container: try PlaceStore.makeContainer(inMemory: true))
        model = AppModel(store: store, settings: AppSettings(defaults: defaults), cache: cache, http: nil,
                         push: RecordingPushTransport(), notificationCenter: center)
        model.clock = { [iso] in iso.date(from: "2026-11-29T15:00:00Z")! }
        model.isPremium = true
        model.homeCity = PlaceCity(id: "2759794", name: "Amsterdam", admin1: "North Holland", country: "NL",
                                   lat: 52.37403, lon: 4.88969, tz: "Europe/Amsterdam")
    }

    private func add(_ fixture: String, as name: String) throws -> Place {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/\(fixture).json"))
        try cache.store(file, fetchedAt: file.generatedAt)
        let c = file.city
        let place = try model.addPlace(name: name, city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1,
                                                                  country: c.country, lat: c.lat, lon: c.lon, tz: c.tz))
        return place
    }

    func testRemindersAreScheduledForImportantDaysOnly() async throws {
        let lena = try add("krakow", as: "Lena")
        await model.settle()
        let ids = Set(center.pending.keys)
        XCTAssertEqual(ids, ["reminder.\(lena.id.uuidString).2026-12-06.3", "reminder.\(lena.id.uuidString).2026-12-06.0"])
        let onTheDay = try XCTUnwrap(center.pending["reminder.\(lena.id.uuidString).2026-12-06.0"])
        XCTAssertEqual(onTheDay.fireDate, iso.date(from: "2026-12-06T08:00:00Z"), "09:00 in Amsterdam")
        XCTAssertEqual(onTheDay.title, "St. Nicholas Day")
    }

    func testRefreshReplacesRemindersAndTheToggleClearsThem() async throws {
        _ = try add("krakow", as: "Lena")
        await model.settle()
        model.clock = { [iso] in iso.date(from: "2026-12-04T10:00:00Z")! }
        await model.refresh(trigger: .scheduled)
        XCTAssertEqual(center.pending.count, 1, "the 3-days-before reminder has passed")
        model.notifications.set("important_day", false)
        await model.refresh(trigger: .scheduled)
        XCTAssertTrue(center.pending.isEmpty)
    }

    func testNoPromptWhileNothingIsReady() async throws {
        await model.refresh(trigger: .scheduled) // no places, as during onboarding
        _ = try add("cebu", as: "Mama")          // public holidays only, no moments
        await model.settle()
        XCTAssertEqual(center.requestCount, 0)
    }

    func testPromptOnceWhenTheFirstReminderIsReady() async throws {
        _ = try add("cebu", as: "Mama")
        await model.settle()
        XCTAssertEqual(center.requestCount, 0)
        _ = try add("krakow", as: "Lena")
        await model.settle()
        await model.refresh(trigger: .scheduled)
        XCTAssertEqual(center.requestCount, 1)
        XCTAssertFalse(center.pending.isEmpty)
    }

    func testDeniedPermissionSchedulesNothingAndDoesNotAskAgain() async throws {
        center.grants = false
        _ = try add("krakow", as: "Lena")
        await model.settle()
        await model.refresh(trigger: .scheduled)
        XCTAssertEqual(center.requestCount, 1)
        XCTAssertTrue(center.pending.isEmpty)
    }

    func testPushMomentAsksPermissionBeforeTheFirstNotification() async throws {
        model.isPremium = false
        _ = try add("cebu", as: "Mama")
        await model.settle()
        XCTAssertEqual(center.requestCount, 0)
        let handled = await model.handlePush(userInfo: ["v": "1", "city_id": "1717512", "moment_id": "storm-1",
                                                        "type": "storm", "severity": "severe"])
        XCTAssertTrue(handled)
        XCTAssertEqual(center.requestCount, 1)
        XCTAssertEqual(center.added.filter { $0.id.hasPrefix("moment.") }.count, 1)
    }
}
