import XCTest
@testable import SkyAway
import SkyAwayKit

/// Settings (REQ-SET-001): stored values, per-place waking windows feeding the call window,
/// notification toggles, attribution.
@MainActor
final class SettingsTests: XCTestCase {
    private var defaults: UserDefaults!
    private var model: AppModel!

    let cebu = PlaceCity(id: "1717512", name: "Cebu City", admin1: "Central Visayas", country: "PH",
                         lat: 10.3157, lon: 123.8854, tz: "Asia/Manila")

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")
        let store = PlaceStore(container: try PlaceStore.makeContainer(inMemory: true))
        let cache = PlaceFileCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        model = AppModel(store: store, settings: AppSettings(defaults: defaults), cache: cache, http: nil)
    }

    func testUnitHomeCityAndDefaultWindowPersist() {
        model.temperatureUnit = .fahrenheit
        model.homeCity = cebu
        model.defaultWakingWindow = WakingWindow(start: 8 * 60, end: 22 * 60)
        let again = AppSettings(defaults: defaults)
        XCTAssertEqual(again.temperatureUnit, .fahrenheit)
        XCTAssertEqual(again.homeCity, cebu)
        XCTAssertEqual(again.defaultWakingWindow, WakingWindow(start: 480, end: 1320))
        XCTAssertEqual(model.homeTimeZone.identifier, "Asia/Manila")
        XCTAssertEqual(model.homeHours, WakingHours(start: 480, end: 1320))
    }

    func testPerPlaceWakingWindowOverridesTheDefault() throws {
        let place = try model.addPlace(name: "Mama", city: cebu)
        XCTAssertTrue(model.showWidgetPrompt, "first place shows the widget prompt")
        XCTAssertEqual(model.hours(for: place), .standard)
        try model.setWakingWindow(WakingWindow(start: 5 * 60, end: 21 * 60), for: place)
        XCTAssertEqual(model.hours(for: place), WakingHours(start: 300, end: 1260))
        model.defaultWakingWindow = WakingWindow(start: 9 * 60, end: 17 * 60)
        XCTAssertEqual(model.hours(for: place), WakingHours(start: 300, end: 1260), "override wins")
        try model.setWakingWindow(nil, for: place)
        XCTAssertEqual(model.hours(for: place), WakingHours(start: 540, end: 1020), "back to the default")
    }

    func testRenameAndDelete() throws {
        let place = try model.addPlace(name: "Mama", city: cebu)
        try model.rename(place, to: "  Mum ")
        XCTAssertEqual(model.places.first?.name, "Mum")
        try model.delete(place)
        XCTAssertTrue(model.places.isEmpty)
    }

    func testNotificationTogglesDefaultOnAndPersist() {
        XCTAssertTrue(NotificationPreferences.types.allSatisfy { model.notifications.isEnabled($0) })
        model.notifications.set("earthquake", false)
        let again = NotificationPreferences(defaults: defaults)
        XCTAssertFalse(again.isEnabled("earthquake"))
        XCTAssertTrue(again.isEnabled("storm"))
        XCTAssertEqual(defaults.object(forKey: "settings.notify.earthquake") as? Bool, false)
    }

    func testAttributionListsTheFourSources() {
        XCTAssertEqual(Attribution.all.map(\.name), ["Open-Meteo", "MET Norway", "GeoNames", "Nager.Date"])
        XCTAssertEqual(AppConfig.privacyPolicyURL.absoluteString, "https://askyaway.app/privacy")
        XCTAssertEqual(AppConfig.dataBaseURL.absoluteString, "https://data.askyaway.app")
        XCTAssertTrue(AppConfig.networkEnabled, "the data host is live (OQ-01)")
    }

    func testSettingsCopyComesFromTheCatalogue() {
        for key in ["set.title", "set.home_city", "set.temperature_unit", "set.unit_celsius", "set.unit_fahrenheit",
                    "set.waking_window", "set.notifications", "set.restore_purchases", "set.about", "set.privacy"] {
            XCTAssertTrue(L10n.has(key), key)
        }
    }
}
