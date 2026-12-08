import Foundation

/// Per-type moment notification toggles (REQ-SET-001). Stored now; S11 schedules from them.
/// Default on for every type. Kept in the app group suite so a later extension can read them.
struct NotificationPreferences: Equatable {
    /// Moment types from place-file.v1 `moments[].type`, plus important-day reminders (REQ-DAY-005).
    static let types = ["first_snow", "heat_wave", "cold_snap", "storm", "earthquake", "hazard_alert",
                        "holiday_tomorrow", "important_day", "offset_change"]

    static func key(_ type: String) -> String { "settings.notify.\(type)" }

    private(set) var enabled: [String: Bool]
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        enabled = Dictionary(uniqueKeysWithValues: Self.types.map { type in
            (type, defaults.object(forKey: Self.key(type)) as? Bool ?? true)
        })
    }

    func isEnabled(_ type: String) -> Bool { enabled[type] ?? true }

    mutating func set(_ type: String, _ on: Bool) {
        enabled[type] = on
        defaults.set(on, forKey: Self.key(type))
    }

    static func == (a: Self, b: Self) -> Bool { a.enabled == b.enabled }
}
