// T104: awake reminders (REQ-DAY-006) and offset-change notices (REQ-DAY-007) are scheduled next to the
// important-day reminders, on the same triggers, as local notifications only, on every tier.
import XCTest
@testable import Meanwhile
import MeanwhileKit

@MainActor
final class LocalNoticeSchedulingTests: XCTestCase {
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
        model.isPremium = false // both are free tier
        model.homeCity = PlaceCity(id: "2759794", name: "Amsterdam", admin1: "North Holland", country: "NL",
                                   lat: 52.37403, lon: 4.88969, tz: "Europe/Amsterdam")
    }

    private func addCebu() async throws -> Place {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
        try cache.store(file, fetchedAt: file.generatedAt)
        let c = file.city
        let place = try model.addPlace(name: "Mama", city: PlaceCity(id: c.id, name: c.name, admin1: c.admin1,
                                                                     country: c.country, lat: c.lat, lon: c.lon, tz: c.tz))
        await model.settle()
        return place
    }

    private func awake(_ place: Place) -> [LocalNotification] {
        center.pending.values.filter { $0.id.hasPrefix("awake.\(place.id.uuidString).") }.sorted { ($0.fireDate ?? .distantPast) < ($1.fireDate ?? .distantPast) }
    }

    func testAwakeReminderIsOffByDefault() async throws {
        let mama = try await addCebu()
        XCTAssertFalse(mama.awakeReminder)
        XCTAssertTrue(awake(mama).isEmpty)
        XCTAssertEqual(center.requestCount, 0, "nothing ready, so no permission prompt")
    }

    func testTurningItOnSchedulesOnePerDayAtTheCallWindowStart() async throws {
        let mama = try await addCebu()
        try model.setAwakeReminder(true, for: mama)
        await model.settle()
        let list = awake(mama)
        XCTAssertEqual(list.count, 7)
        XCTAssertEqual(list.first?.fireDate, iso.date(from: "2026-11-30T06:00:00Z"), "07:00 Amsterdam, when home wakes")
        XCTAssertEqual(list.first?.title, "Mama")
        XCTAssertFalse(list.first?.body.isEmpty ?? true)
        XCTAssertEqual(list.first?.userInfo["kind"], "awake")
        XCTAssertEqual(center.requestCount, 1, "permission is asked when the first reminder is ready")

        try model.setAwakeReminder(false, for: mama)
        await model.settle()
        XCTAssertTrue(awake(mama).isEmpty)
    }

    func testWakingWindowChangesReschedule() async throws {
        let mama = try await addCebu()
        try model.setAwakeReminder(true, for: mama)
        await model.settle()
        model.defaultWakingWindow = WakingWindow(start: 8 * 60, end: 23 * 60)
        await model.settle()
        XCTAssertEqual(awake(mama).first?.fireDate, iso.date(from: "2026-11-30T07:00:00Z"))
        // Mama's own window: Cebu 18:00 is 11:00 in Amsterdam.
        try model.setWakingWindow(WakingWindow(start: 18 * 60, end: 23 * 60), for: mama)
        await model.settle()
        XCTAssertEqual(awake(mama).first?.fireDate, iso.date(from: "2026-11-30T10:00:00Z"))
    }

    func testOffsetNoticeTwoDaysBeforeAndOutsideTheMomentQuota() async throws {
        model.clock = { [iso] in iso.date(from: "2027-03-01T00:00:00Z")! }
        let mama = try await addCebu()
        let notice = try XCTUnwrap(center.pending["offset.\(mama.id.uuidString).2027-03-28"])
        XCTAssertEqual(notice.fireDate, iso.date(from: "2027-03-26T08:00:00Z"), "09:00 Amsterdam, Friday")
        XCTAssertEqual(notice.userInfo["kind"], "offset")
        XCTAssertFalse(notice.body.isEmpty)
        XCTAssertTrue(model.moments.ledger.records.isEmpty, "not counted against the moment quota")
    }

    func testTheirDayShowsTheChangeFromSevenDaysBefore() throws {
        let file = try JSONDecoder().decode(PlaceFile.self, from: TestRepo.data("fixtures/place-files/cebu.json"))
        let c = file.city
        let city = PlaceCity(id: c.id, name: c.name, admin1: c.admin1, country: c.country, lat: c.lat, lon: c.lon, tz: c.tz)
        let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
        func day(_ now: String) -> TheirDayModel {
            TheirDayModel.make(name: "Mama", city: city, file: nil, now: iso.date(from: now)!, unit: .celsius,
                               homeTimeZone: amsterdam, homeHours: .standard, placeHours: .standard,
                               locale: Locale(identifier: "en_GB"))
        }
        XCTAssertNil(day("2027-03-10T12:00:00Z").offsetLine)
        let line = try XCTUnwrap(day("2027-03-22T12:00:00Z").offsetLine)
        XCTAssertTrue(line.contains("Mama"), line)
    }

    func testOffsetTextNamesTheDayAndBothDifferences() {
        let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
        let change = OffsetChange(at: iso.date(from: "2027-03-28T01:00:00Z")!, oldOffset: 7 * 3600, newOffset: 6 * 3600)
        let text = OffsetText.line(change, name: "Mama", homeTimeZone: amsterdam, locale: Locale(identifier: "en_GB"))
        if L10n.has(OffsetText.lineKey) {
            XCTAssertEqual(text, L10n.string(OffsetText.lineKey, ["day": "Sunday", "name": "Mama",
                                                                  "new": L10n.string("offset.ahead", ["hours": "6"]),
                                                                  "old": L10n.string("offset.ahead", ["hours": "7"])]))
        } else {
            XCTAssertEqual(text, "Mama: +7 h \u{2192} +6 h", "neutral fallback until the copy is approved")
        }
        XCTAssertEqual(OffsetText.hours(5 * 3600 + 1800, locale: Locale(identifier: "en_GB")), "5.5")
        XCTAssertEqual(OffsetText.hours(-3 * 3600, locale: Locale(identifier: "nl_NL")), "3")
    }
}
