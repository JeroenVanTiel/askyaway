// Local notification text for a moment (REQ-MOM-002): built on the device from docs/strings and the
// place's display name. The push payload carries no text.
import Foundation

public struct MomentText: Equatable, Sendable {
    public var title: String
    public var body: String

    public init(title: String, body: String) {
        self.title = title
        self.body = body
    }

    public static func titleKey(_ type: String) -> String { "moment.\(type).title" }
    public static func bodyKey(_ type: String) -> String { "moment.\(type).body" }

    /// REQ-MOM-006: moments that relay an official warning or an earthquake. Their sky card carries
    /// `warningNoteKey`; the notification text never does.
    public static let warningTypes: Set<String> = ["storm", "earthquake", "hazard_alert"]
    public static let warningNoteKey = "moment.warning_note"
    public static func isWarning(_ type: String) -> Bool { warningTypes.contains(type) }

    /// - Parameters:
    ///   - lookup: catalogue lookup returning nil for an unknown key (so no raw key is shown).
    ///   - name: the place's display name; it never leaves the device.
    ///   - city: the city's display name.
    ///   - holiday: the holiday name for holiday_tomorrow.
    /// - Returns: nil when the catalogue has no text for this type.
    public static func make(type: String, name: String, city: String, holiday: String? = nil,
                            lookup: (String, [String: String]) -> String?) -> MomentText? {
        var args = ["name": name, "city": city]
        if let holiday { args["holiday"] = holiday }
        guard let title = lookup(titleKey(type), args), let body = lookup(bodyKey(type), args) else { return nil }
        if title.contains("{") || body.contains("{") { return nil } // a placeholder we could not fill
        return MomentText(title: title, body: body)
    }
}
