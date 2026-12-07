import Foundation
import XCTest
@testable import MeanwhileCore

/// Home city from the device time zone (REQ-ONB-001): the zone's namesake city, else the most
/// populous city in the zone.
final class LargestCityTests: XCTestCase {
    func testLargestCityPerZone() throws {
        let search = try CitySearchTests.loadSearch()
        XCTAssertEqual(search.largestCity(inTimeZone: "Europe/Amsterdam")?.name, "Amsterdam")
        XCTAssertEqual(search.largestCity(inTimeZone: "Europe/Warsaw")?.name, "Warsaw")
        XCTAssertEqual(search.largestCity(inTimeZone: "America/Vancouver")?.name, "Vancouver")
        XCTAssertEqual(search.largestCity(inTimeZone: "Europe/Amsterdam")?.tz, "Europe/Amsterdam")
        // No namesake: the most populous city in the zone.
        XCTAssertEqual(search.largestCity(inTimeZone: "America/New_York")?.country, "US")
        XCTAssertNotNil(search.largestCity(inTimeZone: "America/Indiana/Indianapolis"))
    }

    func testUnknownZoneHasNoCity() throws {
        let search = try CitySearchTests.loadSearch()
        XCTAssertNil(search.largestCity(inTimeZone: "Mars/Olympus_Mons"))
        XCTAssertNil(search.largestCity(inTimeZone: "GMT"))
    }
}
