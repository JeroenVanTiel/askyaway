// Their day helpers (REQ-DAY-001, REQ-DAY-004): the 24-hour daylight band, the forecast tile times
// and the "coming up there" list. Pure functions with an injected clock; Foundation only.
import Foundation

/// Daylight over the next 24 hours from the sun model (§8): night and day segments with the
/// sunrise and sunset that fall inside the window.
public struct DaylightBand: Equatable {
    public struct Segment: Equatable {
        public var start: Date
        public var end: Date
        public var isDay: Bool
    }

    public enum Event: Equatable {
        case sunrise(Date)
        case sunset(Date)

        public var date: Date {
            switch self {
            case .sunrise(let d), .sunset(let d): return d
            }
        }
    }

    public var start: Date
    public var end: Date
    public var segments: [Segment]
    /// Sunrises and sunsets inside the window, in time order.
    public var events: [Event]
    /// Set when the window has no sunrise or sunset at all (polar day or night).
    public var polar: PolarState?

    public var firstSunrise: Date? {
        events.lazy.compactMap { if case .sunrise(let d) = $0 { return d } else { return nil } }.first
    }

    public var firstSunset: Date? {
        events.lazy.compactMap { if case .sunset(let d) = $0 { return d } else { return nil } }.first
    }

    /// Position of a moment in the band, 0...1.
    public func fraction(_ date: Date) -> Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        return min(1, max(0, date.timeIntervalSince(start) / total))
    }

    /// Sunrise and sunset use zenith 90.833° (sky model), so "day" is sun altitude above −0.833°.
    public static func make(from now: Date, lat: Double, lon: Double, hours: Double = 24) -> DaylightBand {
        let end = now.addingTimeInterval(hours * 3600)
        let nowMs = now.timeIntervalSince1970 * 1000
        var events: [Event] = []
        var seen = Set<Double>()
        for k in -1...Int(ceil(hours / 24)) + 1 {
            let e = sunEvents(lat: lat, lon: lon, timeMs: nowMs + Double(k) * 86_400_000)
            if let r = e.sunrise, !seen.contains(r) {
                seen.insert(r)
                events.append(.sunrise(Date(timeIntervalSince1970: r / 1000)))
            }
            if let s = e.sunset, !seen.contains(s) {
                seen.insert(s)
                events.append(.sunset(Date(timeIntervalSince1970: s / 1000)))
            }
        }
        events = events.filter { $0.date > now && $0.date < end }.sorted { $0.date < $1.date }

        let startsInDay = sunPosition(lat: lat, lon: lon, timeMs: nowMs).altitude > -0.833
        var segments: [Segment] = []
        var cursor = now
        var isDay = startsInDay
        for event in events {
            segments.append(Segment(start: cursor, end: event.date, isDay: isDay))
            cursor = event.date
            if case .sunrise = event { isDay = true } else { isDay = false }
        }
        segments.append(Segment(start: cursor, end: end, isDay: isDay))
        let polar: PolarState? = events.isEmpty ? (startsInDay ? .day : .night) : nil
        return DaylightBand(start: now, end: end, segments: segments, events: events, polar: polar)
    }
}

/// Forecast tile moments: four tiles 6 hours apart, the first about 3 hours ahead, each on a whole
/// local hour (at 23:40 that is 02:00, 08:00, 14:00, 20:00, as in UI example 3).
public enum ForecastTiles {
    public static func times(now: Date, timeZone: TimeZone, count: Int = 4, step: TimeInterval = 6 * 3600,
                             lead: TimeInterval = 3 * 3600) -> [Date] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return (0..<count).map { i in
            let t = now.addingTimeInterval(lead + Double(i) * step)
            return cal.dateInterval(of: .hour, for: t)?.start ?? t
        }
    }
}

/// "Coming up there" (REQ-DAY-004): the next holidays and important days from place_file.days,
/// from today (local date at the place) up to `withinDays` ahead.
public enum ComingUp {
    public static func next(_ days: [PlaceFile.Day], now: Date, timeZone: TimeZone, limit: Int = 3,
                            withinDays: Int = 60) -> [PlaceFile.Day] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let today = cal.startOfDay(for: now)
        let last = cal.date(byAdding: .day, value: withinDays, to: today) ?? today
        func ymd(_ d: Date) -> String {
            let c = cal.dateComponents([.year, .month, .day], from: d)
            return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }
        let from = ymd(today), to = ymd(last)
        return Array(days.filter { $0.date >= from && $0.date <= to }.sorted { $0.date < $1.date }.prefix(limit))
    }
}
