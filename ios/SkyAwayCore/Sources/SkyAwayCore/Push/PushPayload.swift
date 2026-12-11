// push-payload.v1 (schemas/push-payload.v1.schema.json): an FCM data-only message to topic
// city_<city_id>. It carries no text; the client builds the notification (REQ-MOM-002).
import Foundation

public struct PushPayload: Equatable, Sendable {
    public enum Invalid: Error, Equatable {
        case missing(String)
        case unknownField(String)
        case badValue(String)
    }

    public static let fields: Set<String> = ["v", "city_id", "moment_id", "type", "severity"]
    public static let types: Set<String> = ["first_snow", "heat_wave", "cold_snap", "storm", "earthquake",
                                            "hazard_alert", "holiday_tomorrow"]

    public var cityId: String
    public var momentId: String
    public var type: String
    public var severity: MomentSeverity

    public var topic: String { Self.topic(cityId: cityId) }
    public static func topic(cityId: String) -> String { "city_\(cityId)" }

    public init(cityId: String, momentId: String, type: String, severity: MomentSeverity) {
        self.cityId = cityId
        self.momentId = momentId
        self.type = type
        self.severity = severity
    }

    /// Strict: exactly the contract fields, every value valid.
    public init(data: [String: String]) throws {
        if let unknown = data.keys.sorted().first(where: { !Self.fields.contains($0) }) {
            throw Invalid.unknownField(unknown)
        }
        func value(_ key: String) throws -> String {
            guard let v = data[key] else { throw Invalid.missing(key) }
            return v
        }
        guard try value("v") == "1" else { throw Invalid.badValue("v") }
        let city = try value("city_id")
        guard !city.isEmpty, city.allSatisfy({ $0.isASCII && $0.isNumber }) else { throw Invalid.badValue("city_id") }
        let moment = try value("moment_id")
        guard (1...64).contains(moment.count) else { throw Invalid.badValue("moment_id") }
        let type = try value("type")
        guard Self.types.contains(type) else { throw Invalid.badValue("type") }
        guard let severity = MomentSeverity(rawValue: try value("severity")) else { throw Invalid.badValue("severity") }
        self.init(cityId: city, momentId: moment, type: type, severity: severity)
    }

    /// From an APNs `userInfo` delivered through FCM: drops the transport envelope (aps, from,
    /// collapse_key, gcm.*, google.*, fcm_options), then parses strictly.
    public init(userInfo: [AnyHashable: Any]) throws {
        var data: [String: String] = [:]
        for (key, value) in userInfo {
            guard let key = key as? String else { throw Invalid.unknownField(String(describing: key)) }
            if Self.isTransportKey(key) { continue }
            guard let string = value as? String else { throw Invalid.badValue(key) }
            data[key] = string
        }
        try self.init(data: data)
    }

    static func isTransportKey(_ key: String) -> Bool {
        ["aps", "from", "collapse_key", "fcm_options", "message_type"].contains(key)
            || key.hasPrefix("gcm.") || key.hasPrefix("google.")
    }
}
