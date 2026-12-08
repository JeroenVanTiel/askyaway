// T075: push-payload.v1 parsing; unknown fields rejected (REQ-MOM-002).
import XCTest
@testable import MeanwhileCore

final class PushPayloadTests: XCTestCase {
    private let valid = ["v": "1", "city_id": "3094802", "moment_id": "first_snow-3094802-20261129",
                         "type": "first_snow", "severity": "normal"]

    func testParsesTheFiveContractFields() throws {
        let p = try PushPayload(data: valid)
        XCTAssertEqual(p, PushPayload(cityId: "3094802", momentId: "first_snow-3094802-20261129", type: "first_snow",
                                      severity: .normal))
        XCTAssertEqual(p.topic, "city_3094802")
    }

    func testRejectsUnknownFields() {
        var extra = valid
        extra["name"] = "Lena"
        XCTAssertThrowsError(try PushPayload(data: extra)) { XCTAssertEqual($0 as? PushPayload.Invalid, .unknownField("name")) }
    }

    func testRejectsMissingOrInvalidValues() {
        for (key, value) in [("v", "2"), ("city_id", "12a"), ("moment_id", ""), ("moment_id", String(repeating: "x", count: 65)),
                             ("type", "volcano"), ("type", "important_day"), ("severity", "high")] {
            var bad = valid
            bad[key] = value
            XCTAssertThrowsError(try PushPayload(data: bad), "\(key)=\(value)")
        }
        var missing = valid
        missing["severity"] = nil
        XCTAssertThrowsError(try PushPayload(data: missing)) { XCTAssertEqual($0 as? PushPayload.Invalid, .missing("severity")) }
    }

    /// APNs userInfo from FCM wraps the data in transport keys (aps, gcm.*, google.*); only those are ignored.
    func testUserInfoIgnoresTransportKeysOnly() throws {
        var info: [AnyHashable: Any] = valid
        info["aps"] = ["content-available": 1]
        info["gcm.message_id"] = "123"
        info["google.c.sender.id"] = "456"
        info["from"] = "/topics/city_3094802"
        XCTAssertEqual(try PushPayload(userInfo: info).cityId, "3094802")
        info["display_name"] = "Lena"
        XCTAssertThrowsError(try PushPayload(userInfo: info))
    }

    func testEnumsMatchTheSchema() throws {
        let schema = try JSONSerialization.jsonObject(with: TestSupport.data("schemas/push-payload.v1.schema.json")) as! [String: Any]
        let props = schema["properties"] as! [String: [String: Any]]
        XCTAssertEqual(Set(props["type"]!["enum"] as! [String]), PushPayload.types)
        XCTAssertEqual(Set(props.keys), PushPayload.fields)
    }
}
