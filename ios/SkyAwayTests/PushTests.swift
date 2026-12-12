// T075: topic city_<id> follows the places; a valid push refetches that city's place file and posts a
// locally built notification; an invalid payload does nothing (REQ-MOM-002, OQ-05).
import XCTest
@testable import SkyAway
import SkyAwayKit

@MainActor
final class PushTests: XCTestCase {
    private var defaults: UserDefaults!
    private var transport: RecordingPushTransport!
    private var center: InMemoryNotificationCenter!
    private var http: FixtureHTTP!
    private var model: AppModel!

    let krakow = PlaceCity(id: "3094802", name: "Kraków", admin1: "Lesser Poland", country: "PL",
                           lat: 50.06143, lon: 19.93658, tz: "Europe/Warsaw")
    let cebu = PlaceCity(id: "1717512", name: "Cebu City", admin1: "Central Visayas", country: "PH",
                         lat: 10.3157, lon: 123.8854, tz: "Asia/Manila")

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")
        transport = RecordingPushTransport()
        center = InMemoryNotificationCenter(status: .authorized)
        http = try FixtureHTTP(files: ["3094802": TestRepo.data("fixtures/place-files/krakow.json")])
        let store = PlaceStore(container: try PlaceStore.makeContainer(inMemory: true))
        let cache = PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        model = AppModel(store: store, settings: AppSettings(defaults: defaults), cache: cache, http: http,
                         push: transport, notificationCenter: center)
        model.isPremium = true
    }

    func testTopicsFollowPlaceAddAndRemove() async throws {
        let lena = try model.addPlace(name: "Lena", city: krakow)
        await model.settle()
        XCTAssertEqual(transport.subscribed, ["city_3094802"])
        let piotr = try model.addPlace(name: "Piotr", city: krakow)
        let mama = try model.addPlace(name: "Mama", city: cebu)
        await model.settle()
        XCTAssertEqual(transport.subscribed, ["city_3094802", "city_1717512"], "one topic per city")
        try model.delete(lena)
        await model.settle()
        XCTAssertEqual(transport.unsubscribed, [], "Piotr is still in Kraków")
        try model.delete(piotr)
        try model.delete(mama)
        await model.settle()
        XCTAssertEqual(Set(transport.unsubscribed), ["city_3094802", "city_1717512"])
    }

    func testValidPushRefetchesThatCityAndPostsLocalText() async throws {
        _ = try model.addPlace(name: "Lena", city: krakow)
        await model.settle()
        http.requests.removeAll()
        let handled = await model.handlePush(userInfo: [
            "v": "1", "city_id": "3094802", "moment_id": "first_snow-3094802-20261129",
            "type": "first_snow", "severity": "normal", "aps": ["content-available": 1],
        ])
        XCTAssertTrue(handled)
        XCTAssertEqual(http.requests, ["3094802"], "the push refetches that city's place file")
        let posted = center.added.filter { $0.id.hasPrefix("moment.") }
        XCTAssertEqual(posted.count, 1)
        XCTAssertEqual(posted.first?.title, "First snow in Kraków")
        XCTAssertTrue(posted.first?.body.contains("Lena") ?? false, "display name added on the device")
        XCTAssertEqual(posted.first?.userInfo["momentId"], "first_snow-3094802-20261129")
    }

    func testInvalidPayloadIsRejected() async throws {
        _ = try model.addPlace(name: "Lena", city: krakow)
        await model.settle()
        http.requests.removeAll()
        let handled = await model.handlePush(userInfo: [
            "v": "1", "city_id": "3094802", "moment_id": "x", "type": "first_snow", "severity": "normal",
            "text": "It is snowing where Lena is",
        ])
        XCTAssertFalse(handled)
        XCTAssertTrue(http.requests.isEmpty)
        XCTAssertFalse(center.added.contains { $0.id.hasPrefix("moment.") })
    }

    func testSameMomentByPushAndPlaceFileNotifiesOnce() async throws {
        _ = try model.addPlace(name: "Lena", city: krakow)
        let info: [AnyHashable: Any] = ["v": "1", "city_id": "3094802", "moment_id": "first_snow-3094802-20261129",
                                        "type": "first_snow", "severity": "normal"]
        _ = await model.handlePush(userInfo: info)
        _ = await model.handlePush(userInfo: info)
        await model.settle()
        XCTAssertEqual(center.added.filter { $0.id.hasPrefix("moment.") }.count, 1)
    }
}

/// Records topic calls instead of talking to FCM.
final class RecordingPushTransport: PushTransport {
    var subscribed: [String] = []
    var unsubscribed: [String] = []
    func subscribe(topic: String) async throws { subscribed.append(topic) }
    func unsubscribe(topic: String) async throws { unsubscribed.append(topic) }
}

/// Serves fixture place files by city id and records which cities were requested.
final class FixtureHTTP: HTTPClient {
    var files: [String: Data]
    var requests: [String] = []
    init(files: [String: Data]) { self.files = files }
    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let id = request.url.deletingPathExtension().lastPathComponent
        requests.append(id)
        guard let body = files[id] else { return HTTPResponse(status: 404, body: Data()) }
        return HTTPResponse(status: 200, body: body)
    }
}

@MainActor
final class QuietMomentTests: XCTestCase {
    func testSuppressedMomentShowsInTheirDayWithoutANotification() async throws {
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let center = InMemoryNotificationCenter(status: .authorized)
        let store = PlaceStore(container: try PlaceStore.makeContainer(inMemory: true))
        let cache = PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let model = AppModel(store: store, settings: AppSettings(defaults: defaults), cache: cache, http: nil,
                             push: RecordingPushTransport(), notificationCenter: center)
        model.isPremium = false
        let lena = try model.addPlace(name: "Lena", city: PlaceCity(id: "3094802", name: "Kraków", admin1: nil, country: "PL",
                                                                    lat: 50.06, lon: 19.94, tz: "Europe/Warsaw"))
        await model.settle()
        for (id, type) in [("snow-1", "first_snow"), ("storm-2", "storm")] {
            _ = await model.handlePush(userInfo: ["v": "1", "city_id": "3094802", "moment_id": id, "type": type,
                                                  "severity": "normal"])
        }
        XCTAssertEqual(center.added.filter { $0.id.hasPrefix("moment.") }.count, 1, "72 h limit")
        let quiet = model.quietMoments(for: lena, now: Date())
        XCTAssertEqual(quiet.map(\.momentId), ["storm-2"])
        XCTAssertEqual(quiet.first?.line, "Storm expected in Kraków")
        model.open(placeId: lena.id, momentId: "storm-2")
        XCTAssertEqual(model.presentedCard, CardRef(placeId: lena.id, momentId: "storm-2"))
        XCTAssertNotNil(model.cardModel(for: model.presentedCard!, now: Date()))
    }
}
