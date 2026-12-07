import XCTest
import MeanwhileKit

final class AppSettingsTests: XCTestCase {
    private var defaults: UserDefaults!
    private var settings: AppSettings!

    override func setUp() {
        defaults = UserDefaults(suiteName: "test.\(UUID().uuidString)")
        settings = AppSettings(defaults: defaults)
    }

    func testDefaults() {
        XCTAssertEqual(settings.temperatureUnit, .celsius)
        XCTAssertEqual(settings.defaultWakingWindow, .standard)
        XCTAssertNil(settings.homeCity)
    }

    func testValuesPersistInTheSuite() {
        settings.temperatureUnit = .fahrenheit
        settings.defaultWakingWindow = WakingWindow(start: 480, end: 1320)
        let home = PlaceCity(id: "2759794", name: "Amsterdam", admin1: "North Holland", country: "NL",
                             lat: 52.374, lon: 4.8897, tz: "Europe/Amsterdam")
        settings.homeCity = home
        let again = AppSettings(defaults: defaults)
        XCTAssertEqual(again.temperatureUnit, .fahrenheit)
        XCTAssertEqual(again.defaultWakingWindow, WakingWindow(start: 480, end: 1320))
        XCTAssertEqual(again.homeCity, home)
    }

    func testSharedSettingsUseTheAppGroupSuite() {
        XCTAssertEqual(AppSettings.suiteName, AppGroup.identifier)
    }

    func testTemperatureFormatting() {
        XCTAssertEqual(TemperatureFormat.string(celsius: 27.4, unit: .celsius), "27°")
        XCTAssertEqual(TemperatureFormat.string(celsius: 25.5, unit: .celsius), "26°")
        XCTAssertEqual(TemperatureFormat.string(celsius: -0.6, unit: .celsius), "\u{2212}1°")
        XCTAssertEqual(TemperatureFormat.string(celsius: -0.4, unit: .celsius), "0°")
        XCTAssertEqual(TemperatureFormat.string(celsius: 31, unit: .fahrenheit), "88°")
        XCTAssertEqual(TemperatureFormat.degrees(celsius: -1.2, unit: .celsius), -1)
    }
}
