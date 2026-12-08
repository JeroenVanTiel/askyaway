// T074: notification text from docs/strings plus the display name (REQ-MOM-002).
import XCTest
@testable import MeanwhileCore

final class MomentTextTests: XCTestCase {
    private func catalogue(_ locale: String) throws -> (String, [String: String]) -> String? {
        let strings = try JSONDecoder().decode([String: String].self, from: TestSupport.data("docs/strings/\(locale).json"))
        return { key, args in
            guard var text = strings[key] else { return nil }
            for (name, value) in args { text = text.replacingOccurrences(of: "{\(name)}", with: value) }
            return text
        }
    }

    func testFirstSnowUsesTheDisplayName() throws {
        let text = try XCTUnwrap(MomentText.make(type: "first_snow", name: "Lena", city: "Kraków", lookup: catalogue("en")))
        XCTAssertEqual(text.title, "First snow in Kraków")
        XCTAssertTrue(text.body.contains("snow where Lena is"), text.body)
    }

    func testEveryPushTypeHasTextInEnglishAndDutch() throws {
        for locale in ["en", "nl"] {
            let lookup = try catalogue(locale)
            for type in ["first_snow", "heat_wave", "cold_snap", "storm", "earthquake", "hazard_alert", "holiday_tomorrow"] {
                let text = MomentText.make(type: type, name: "Lena", city: "Kraków", holiday: "Wigilia", lookup: lookup)
                XCTAssertNotNil(text, "\(locale) \(type)")
                XCTAssertFalse(text?.body.contains("{") ?? true)
            }
        }
    }

    func testUnknownTypeOrUnfilledPlaceholderGivesNoText() throws {
        let lookup = try catalogue("en")
        XCTAssertNil(MomentText.make(type: "volcano", name: "Lena", city: "Kraków", lookup: lookup))
        XCTAssertNil(MomentText.make(type: "holiday_tomorrow", name: "Lena", city: "Kraków", lookup: lookup),
                     "holiday name missing")
    }
}
