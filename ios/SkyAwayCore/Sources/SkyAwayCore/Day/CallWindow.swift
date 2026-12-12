// Call window (REQ-DAY-002) and call badge (REQ-DAY-003). Pure functions: the clock and both time
// zones are injected, so every case is table-testable and DST is handled by Calendar in each zone.
// Foundation only (builds on Linux and Windows).
import Foundation

/// A daily waking window in local wall-clock minutes since midnight. `end` may be at or before
/// `start` for a window that crosses midnight; `end` may be 1440 (midnight). `start == end` means
/// awake all day.
public struct WakingHours: Equatable, Hashable, Sendable, Codable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }

    /// 07:00–23:00, the spec's default.
    public static let standard = WakingHours(start: 7 * 60, end: 23 * 60)

    var isAllDay: Bool { start == end || (start == 0 && end == 1440) }

    /// True when the local minute of the day (0..<1440) is inside the window (start inclusive, end exclusive).
    public func contains(minute m: Int) -> Bool {
        if isAllDay { return true }
        if start < end { return m >= start && m < end }
        return m >= start || m < end % 1440
    }
}

public enum CallBadge: String, Equatable, Sendable {
    case goodTime, early, late, none

    /// docs/strings key; nil for no badge.
    public var stringKey: String? {
        switch self {
        case .goodTime: return "badge.good_time"
        case .early: return "badge.early"
        case .late: return "badge.late"
        case .none: return nil
        }
    }
}

public enum CallWindowResult: Equatable, Sendable {
    /// The first time both are awake within the horizon (clipped to now and to the horizon).
    case window(DateInterval)
    /// No shared waking hours within the horizon. `next` is the next overlap after that (only DST
    /// shifts can produce one), searched up to `CallWindow.searchDays` ahead.
    case noOverlap(next: DateInterval?)
}

public enum CallWindow {
    public static let horizon: TimeInterval = 24 * 3600
    public static let searchDays = 14

    /// The intersection of the home and place waking windows over the next 24 hours.
    public static func compute(now: Date, home: TimeZone, homeHours: WakingHours,
                               place: TimeZone, placeHours: WakingHours,
                               horizon: TimeInterval = CallWindow.horizon) -> CallWindowResult {
        let days = searchDays + 2
        let a = wakingIntervals(hours: homeHours, tz: home, around: now, days: days)
        let b = wakingIntervals(hours: placeHours, tz: place, around: now, days: days)
        let limit = now.addingTimeInterval(horizon)
        var first: DateInterval?
        for overlap in intersect(a, b) where overlap.end > now {
            let start = max(overlap.start, now)
            guard overlap.end > start else { continue }
            first = DateInterval(start: start, end: overlap.end)
            break
        }
        guard let found = first else { return .noOverlap(next: nil) }
        if found.start < limit {
            return .window(DateInterval(start: found.start, end: min(found.end, limit)))
        }
        return .noOverlap(next: found)
    }

    /// Badge for now: good time when both are awake (now inside the call window); otherwise, when the
    /// place is asleep, early or late there. The place's sleep is split at its midpoint: the first
    /// half is "late there", the second half "early there". Nothing when only home is asleep.
    public static func badge(now: Date, home: TimeZone, homeHours: WakingHours,
                             place: TimeZone, placeHours: WakingHours) -> CallBadge {
        let placeMinute = minuteOfDay(now, tz: place)
        let placeAwake = placeHours.contains(minute: placeMinute)
        let homeAwake = homeHours.contains(minute: minuteOfDay(now, tz: home))
        if placeAwake { return homeAwake ? .goodTime : .none }
        let gapStart = placeHours.end % 1440
        let gapLength = ((placeHours.start - gapStart) % 1440 + 1440) % 1440
        let offset = ((placeMinute - gapStart) % 1440 + 1440) % 1440
        return Double(offset) < Double(gapLength) / 2 ? .late : .early
    }

    /// Status for a planned moment on Their day: the badge at that moment, or "plan.you_asleep" when
    /// they are awake but it is outside your waking hours (the case the badge leaves blank).
    public static func planStatusKey(at date: Date, home: TimeZone, homeHours: WakingHours,
                                     place: TimeZone, placeHours: WakingHours) -> String {
        badge(now: date, home: home, homeHours: homeHours, place: place, placeHours: placeHours).stringKey
            ?? "plan.you_asleep"
    }

    /// A planned moment rounded to the nearest `minutes` step of absolute time (half hours line up
    /// with whole and half-hour time zones).
    public static func snap(_ date: Date, minutes: Int = 30) -> Date {
        let step = TimeInterval(minutes * 60)
        return Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / step).rounded() * step)
    }

    // MARK: helpers

    static func calendar(_ tz: TimeZone) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return cal
    }

    static func minuteOfDay(_ date: Date, tz: TimeZone) -> Int {
        let c = calendar(tz).dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// The instant a local day reaches a wall-clock minute. A time skipped by DST resolves to the
    /// moment the clock jumps (e.g. 02:30 on a spring-forward day is 03:00); a repeated time uses
    /// its first occurrence. Minute 1440 is the next local midnight.
    static func instant(day: Date, minute: Int, cal: Calendar) -> Date {
        if minute >= 1440 {
            let next = cal.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86400)
            return cal.startOfDay(for: next)
        }
        if minute <= 0 { return day }
        let parts = DateComponents(hour: minute / 60, minute: minute % 60, second: 0)
        return cal.nextDate(after: day.addingTimeInterval(-1), matching: parts,
                            matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
            ?? day.addingTimeInterval(TimeInterval(minute * 60))
    }

    /// Absolute waking intervals for local days from yesterday to `days` ahead, merged and sorted.
    static func wakingIntervals(hours: WakingHours, tz: TimeZone, around now: Date, days: Int) -> [DateInterval] {
        let cal = calendar(tz)
        let today = cal.startOfDay(for: now)
        var out: [DateInterval] = []
        for i in -1...days {
            guard let shifted = cal.date(byAdding: .day, value: i, to: today) else { continue }
            let day = cal.startOfDay(for: shifted)
            let start: Date, end: Date
            if hours.isAllDay {
                start = day
                end = instant(day: day, minute: 1440, cal: cal)
            } else if hours.start < hours.end {
                start = instant(day: day, minute: hours.start, cal: cal)
                end = instant(day: day, minute: hours.end, cal: cal)
            } else {
                start = instant(day: day, minute: hours.start, cal: cal)
                let nextDay = instant(day: day, minute: 1440, cal: cal)
                end = instant(day: nextDay, minute: hours.end % 1440, cal: cal)
            }
            if end > start { out.append(DateInterval(start: start, end: end)) }
        }
        return merge(out)
    }

    static func merge(_ list: [DateInterval]) -> [DateInterval] {
        var merged: [DateInterval] = []
        for interval in list.sorted(by: { $0.start < $1.start }) {
            if let last = merged.last, interval.start <= last.end {
                merged[merged.count - 1] = DateInterval(start: last.start, end: max(last.end, interval.end))
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    /// Non-empty pairwise intersections of two sorted, merged lists, in time order.
    static func intersect(_ a: [DateInterval], _ b: [DateInterval]) -> [DateInterval] {
        var i = 0, j = 0
        var out: [DateInterval] = []
        while i < a.count && j < b.count {
            let start = max(a[i].start, b[j].start)
            let end = min(a[i].end, b[j].end)
            if end > start { out.append(DateInterval(start: start, end: end)) }
            if a[i].end < b[j].end { i += 1 } else { j += 1 }
        }
        return out
    }
}
