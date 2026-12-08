import Foundation

/// `wx.<condition>.<intensity>.<day|night>` for an hourly weather code, a port of
/// pipeline/src/summary-key.ts. The place file only carries `now.summary_key`; the widget shows
/// up to 24 hours ahead from the cache, so later frames derive the key from the nearest hour.
public enum WeatherSummary {
    /// `now.summary_key` describes the weather at `generated_at`; it is used within this window.
    public static let nowWindow: TimeInterval = 30 * 60

    /// The caption key for `date`, shared by the app and the widget so the caption always matches
    /// the sky drawn for that moment: the file's own key near `generated_at`, otherwise derived from
    /// the nearest hour's weather code and whether the sun is up.
    public static func key(for file: PlaceFile, at date: Date, sky: SkyExpected? = nil) -> String {
        guard abs(date.timeIntervalSince(file.generatedAt)) >= nowWindow,
              let hour = PlaceSky.nearestHour(in: file, to: date),
              let sky = sky ?? (try? PlaceSky.sky(for: file, at: date)) else {
            return file.now.summaryKey
        }
        return key(wmoCode: hour.wmoCode, isDay: sky.sunAltitudeDeg > -0.833)
    }

    private static let codes: [Int: (String, String)] = [
        0: ("clear", "none"), 1: ("clear", "none"), 2: ("partly_cloudy", "none"), 3: ("overcast", "none"),
        45: ("fog", "none"), 48: ("fog", "none"),
        51: ("drizzle", "light"), 53: ("drizzle", "moderate"), 55: ("drizzle", "heavy"),
        56: ("drizzle", "light"), 57: ("drizzle", "heavy"),
        61: ("rain", "light"), 63: ("rain", "moderate"), 65: ("rain", "heavy"),
        66: ("rain", "light"), 67: ("rain", "heavy"),
        71: ("snow", "light"), 73: ("snow", "moderate"), 75: ("snow", "heavy"), 77: ("snow", "light"),
        80: ("rain", "light"), 81: ("rain", "moderate"), 82: ("rain", "heavy"),
        85: ("snow", "light"), 86: ("snow", "heavy"),
        95: ("thunderstorm", "none"), 96: ("thunderstorm", "none"), 99: ("thunderstorm", "none"),
    ]

    /// Codes WMO 4677 defines but Open-Meteo never sends: fall back on the code's family.
    private static func family(_ code: Int) -> (String, String) {
        switch code {
        case 40...49, 10...19: return ("fog", "none")
        case 50...59: return ("drizzle", "moderate")
        case 60...69: return ("rain", "moderate")
        case 70...79: return ("snow", "moderate")
        case 80...84: return ("rain", "moderate")
        case 85...89: return ("snow", "moderate")
        case 90...99: return ("thunderstorm", "none")
        default: return ("overcast", "none")
        }
    }

    public static func key(wmoCode: Int, isDay: Bool) -> String {
        let (condition, intensity) = codes[wmoCode] ?? family(wmoCode)
        return "wx.\(condition).\(intensity).\(isDay ? "day" : "night")"
    }
}
