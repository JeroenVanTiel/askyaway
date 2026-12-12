// S11: FCM topics through a seam over Messaging, topics synced again when the FCM registration token
// arrives, and remote registration once notification permission is granted. No Firebase project is
// touched: the tests use fakes.
import XCTest
@testable import SkyAway
import SkyAwayKit

/// Records Messaging topic calls; fails while `failing` is set (as FCM can before the APNs token).
final class FakeTopicMessaging: TopicMessaging {
    var subscribed: [String] = []
    var unsubscribed: [String] = []
    var failing = false
    struct Failure: Error {}
    func subscribe(toTopic topic: String) async throws {
        if failing { throw Failure() }
        subscribed.append(topic)
    }
    func unsubscribe(fromTopic topic: String) async throws {
        if failing { throw Failure() }
        unsubscribed.append(topic)
    }
}

@MainActor
final class FCMPushTransportTests: XCTestCase {
    let krakow = PlaceCity(id: "3094802", name: "Kraków", admin1: "Lesser Poland", country: "PL",
                           lat: 50.06143, lon: 19.93658, tz: "Europe/Warsaw")

    func testTopicCallsMapOntoMessaging() async throws {
        let fake = FakeTopicMessaging()
        let transport = FCMPushTransport(messaging: { fake })
        try await transport.subscribe(topic: "city_3094802")
        try await transport.unsubscribe(topic: "city_1717512")
        XCTAssertEqual(fake.subscribed, ["city_3094802"])
        XCTAssertEqual(fake.unsubscribed, ["city_1717512"])
    }

    func testOnlyTopicNamesReachMessaging() async {
        let fake = FakeTopicMessaging()
        let transport = FCMPushTransport(messaging: { fake })
        for bad in ["Mama", "city_", "3094802", "city_Kraków", "city_1 2", "/topics/city_1"] {
            do {
                try await transport.subscribe(topic: bad)
                XCTFail("\(bad) reached the transport")
            } catch {
                XCTAssertEqual(error as? PushTopicError, .notATopic(bad))
            }
        }
        XCTAssertTrue(fake.subscribed.isEmpty)
        XCTAssertTrue(FCMPushTransport.isTopic(PushPayload.topic(cityId: "3094802")))
    }

    func testWithoutFirebaseTheCallFailsSoTopicSyncDoesNotRecordIt() async throws {
        let transport = FCMPushTransport(messaging: { nil })
        do {
            try await transport.subscribe(topic: "city_3094802")
            XCTFail("subscribed without Firebase")
        } catch {
            XCTAssertEqual(error as? PushTopicError, .notConfigured)
        }
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let sync = TopicSync(defaults: defaults, transport: transport)
        await sync.sync(cityIds: ["3094802"])
        XCTAssertTrue(sync.subscribed.isEmpty)
    }

    // MARK: resync when the FCM registration token arrives

    private func model(_ fake: FakeTopicMessaging) throws -> AppModel {
        let defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")!
        let cache = PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        return AppModel(store: PlaceStore(container: try PlaceStore.makeContainer(inMemory: true)),
                        settings: AppSettings(defaults: defaults), cache: cache, http: nil,
                        push: FCMPushTransport(messaging: { fake }),
                        notificationCenter: InMemoryNotificationCenter(status: .authorized))
    }

    func testTopicsSyncAgainWhenTheTokenArrives() async throws {
        let fake = FakeTopicMessaging()
        fake.failing = true // before the APNs/FCM token
        let model = try model(fake)
        _ = try model.addPlace(name: "Lena", city: krakow)
        await model.settle()
        XCTAssertTrue(model.topics.subscribed.isEmpty, "a failed subscribe is not recorded")

        fake.failing = false
        let delegate = AppDelegate()
        delegate.model = model
        await delegate.registrationTokenArrived()
        XCTAssertEqual(fake.subscribed, ["city_3094802"])
        XCTAssertEqual(model.topics.subscribed, ["city_3094802"])
    }

    func testATokenBeforeTheModelIsAttachedStillSyncs() async throws {
        let fake = FakeTopicMessaging()
        fake.failing = true
        let model = try model(fake)
        _ = try model.addPlace(name: "Lena", city: krakow)
        await model.settle()

        fake.failing = false
        let delegate = AppDelegate()
        await delegate.registrationTokenArrived() // no model yet
        delegate.model = model
        for _ in 0..<50 where model.topics.subscribed.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(model.topics.subscribed, ["city_3094802"])
    }

    // MARK: remote registration follows the permission answer

    func testRegistrationHookRunsOnlyWhenPermissionIsGranted() async {
        var calls = 0
        let granted = PermissionCoordinator(center: InMemoryNotificationCenter(status: .authorized))
        granted.onAuthorized = { calls += 1 }
        let yes = await granted.ensureAuthorized()
        XCTAssertTrue(yes)
        XCTAssertEqual(calls, 1)

        let denied = PermissionCoordinator(center: InMemoryNotificationCenter(status: .denied))
        denied.onAuthorized = { calls += 1 }
        let no = await denied.ensureAuthorized()
        XCTAssertFalse(no)
        XCTAssertEqual(calls, 1)
    }

    func testFirebaseStaysOffUnderTests() {
        XCTAssertFalse(PushSetup.isEnabled, "the unit-test host must not configure Firebase")
    }
}
