import XCTest
@testable import SkyAwayCore

final class CallLinksTests: XCTestCase {
    func testInternationalNumber() throws {
        let links = try XCTUnwrap(CallLinks(number: "+63 917 555 0142"))
        XCTAssertEqual(links.phone.absoluteString, "tel:+639175550142")
        XCTAssertEqual(links.faceTime.absoluteString, "facetime:+639175550142")
        XCTAssertEqual(links.whatsApp?.absoluteString, "whatsapp://send?phone=639175550142")
    }

    func testDoubleZeroPrefixCountsAsInternational() throws {
        let links = try XCTUnwrap(CallLinks(number: "0031 (6) 12-34-56-78"))
        XCTAssertEqual(links.phone.absoluteString, "tel:+31612345678")
        XCTAssertEqual(links.whatsApp?.absoluteString, "whatsapp://send?phone=31612345678")
    }

    func testLocalNumberHasNoWhatsApp() throws {
        let links = try XCTUnwrap(CallLinks(number: "06 1234 5678"))
        XCTAssertEqual(links.phone.absoluteString, "tel:0612345678")
        XCTAssertNil(links.whatsApp)
    }

    func testNoDigits() {
        XCTAssertNil(CallLinks(number: " "))
        XCTAssertNil(CallLinks(number: "+"))
    }
}
