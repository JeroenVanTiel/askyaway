import Foundation

public enum TemperatureUnit: String, CaseIterable, Sendable {
    case celsius, fahrenheit
}

/// User settings shared by the app and the widget through the app group's UserDefaults suite.
/// Settings UI (REQ-SET-001) is S09; the widget only reads.
public final class AppSettings {
    public static let suiteName = AppGroup.identifier
    public static let shared = AppSettings(defaults: UserDefaults(suiteName: suiteName) ?? .standard)

    public enum Key {
        public static let temperatureUnit = "settings.temperatureUnit"
        public static let defaultWakeStart = "settings.defaultWakeStartMinutes"
        public static let defaultWakeEnd = "settings.defaultWakeEndMinutes"
        public static let homeCity = "settings.homeCity"
    }

    public let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// °C by default (REQ-SKY-001).
    public var temperatureUnit: TemperatureUnit {
        get { defaults.string(forKey: Key.temperatureUnit).flatMap(TemperatureUnit.init) ?? .celsius }
        set { defaults.set(newValue.rawValue, forKey: Key.temperatureUnit) }
    }

    public var defaultWakingWindow: WakingWindow {
        get {
            guard defaults.object(forKey: Key.defaultWakeStart) != nil, defaults.object(forKey: Key.defaultWakeEnd) != nil else {
                return .standard
            }
            return WakingWindow(start: defaults.integer(forKey: Key.defaultWakeStart), end: defaults.integer(forKey: Key.defaultWakeEnd))
        }
        set {
            defaults.set(newValue.start, forKey: Key.defaultWakeStart)
            defaults.set(newValue.end, forKey: Key.defaultWakeEnd)
        }
    }

    /// The user's home city; nil until chosen (derive a default from TimeZone.current, REQ-ONB-001).
    public var homeCity: PlaceCity? {
        get { defaults.data(forKey: Key.homeCity).flatMap { try? JSONDecoder().decode(PlaceCity.self, from: $0) } }
        set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: Key.homeCity) }
    }
}

/// "27°" / "−1°" as in the UI examples: whole degrees, a true minus sign, no unit letter.
public enum TemperatureFormat {
    public static func degrees(celsius: Double, unit: TemperatureUnit) -> Int {
        let value = unit == .celsius ? celsius : celsius * 9 / 5 + 32
        let rounded = Int(value.rounded())
        return rounded == 0 ? 0 : rounded
    }

    public static func string(celsius: Double, unit: TemperatureUnit) -> String {
        let d = degrees(celsius: celsius, unit: unit)
        return d < 0 ? "\u{2212}\(-d)°" : "\(d)°"
    }
}
