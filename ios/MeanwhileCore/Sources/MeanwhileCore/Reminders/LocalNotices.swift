// Awake reminders (REQ-DAY-006) and time-difference change notices (REQ-DAY-007). Both are planned on
// the device from the waking windows and the OS time-zone database, are local notifications only, and
// are available on every tier. Neither counts against the moment quota (REQ-MOM-003).
// Foundation only (builds on Linux and Windows).
import Foundation

public struct AwakeReminder: Equatable, Sendable {
    /// awake.<placeId>.<homeDate>
    public var id: String
    public var placeId: String
    /// The home-local day, yyyy-MM-dd (one reminder per place per day).
    public var homeDate: String
    /// When the call window opens.
    public var fireDate: Date
}

public enum AwakePlanner {
    /// Days planned ahead; the app replans on every foreground, refresh and settings change.
    public static let days = 7

    public static func identifierPrefix(placeId: String) -> String { "awake.\(placeId)." }

    /// One reminder per home day at the moment the call window opens (both awake). A window that is
    /// already open at `now` has opened, so today gets nothing. Because the call window is the
    /// intersection with the home waking hours, a reminder never fires while home is asleep.
    public static func plan(placeId: String, now: Date, home: TimeZone, homeHours: WakingHours,
                            place: TimeZone, placeHours: WakingHours, days: Int = AwakePlanner.days) -> [AwakeReminder] {
        let a = CallWindow.wakingIntervals(hours: homeHours, tz: home, around: now, days: days + 1)
        let b = CallWindow.wakingIntervals(hours: placeHours, tz: place, around: now, days: days + 1)
        let limit = now.addingTimeInterval(TimeInterval(days) * 86400)
        let cal = CallWindow.calendar(home)
        var seen = Set<String>()
        var out: [AwakeReminder] = []
        for overlap in CallWindow.intersect(a, b) where overlap.start > now && overlap.start < limit {
            guard homeHours.contains(minute: CallWindow.minuteOfDay(overlap.start, tz: home)) else { continue }
            let day = LocalDay.string(overlap.start, cal)
            guard seen.insert(day).inserted else { continue }
            out.append(AwakeReminder(id: identifierPrefix(placeId: placeId) + day, placeId: placeId,
                                     homeDate: day, fireDate: overlap.start))
        }
        return out
    }
}

/// A change in the offset between a place and home, in seconds (place minus home; positive = ahead).
public struct OffsetChange: Equatable, Sendable {
    public var at: Date
    public var oldOffset: Int
    public var newOffset: Int

    public init(at: Date, oldOffset: Int, newOffset: Int) {
        self.at = at
        self.oldOffset = oldOffset
        self.newOffset = newOffset
    }
}

public struct OffsetNotice: Equatable, Sendable {
    /// offset.<placeId>.<homeDate of the change>
    public var id: String
    public var placeId: String
    public var change: OffsetChange
    /// The home-local day the change happens, yyyy-MM-dd.
    public var homeDate: String
    public var fireDate: Date
}

public enum OffsetChangePlanner {
    /// Their day shows the change from this long before it.
    public static let lineLead: TimeInterval = 7 * 86400
    public static let noticeDaysBefore = 2
    public static let noticeHour = 9
    public static let defaultHorizonDays = 60

    public static func identifierPrefix(placeId: String) -> String { "offset.\(placeId)." }

    /// Every instant in [from, until) where a daylight-saving change on either side alters the offset.
    public static func changes(home: TimeZone, place: TimeZone, from: Date, until: Date) -> [OffsetChange] {
        var instants = Set<Date>()
        for tz in [home, place] {
            var cursor = from
            while let next = tz.nextDaylightSavingTimeTransition(after: cursor), next < until {
                instants.insert(next)
                cursor = next
            }
        }
        func offset(_ d: Date) -> Int { place.secondsFromGMT(for: d) - home.secondsFromGMT(for: d) }
        return instants.sorted().compactMap { t in
            let before = offset(t.addingTimeInterval(-1)), after = offset(t)
            return before == after ? nil : OffsetChange(at: t, oldOffset: before, newOffset: after)
        }
    }

    /// The change Their day shows now: the next one within 7 days, nil otherwise.
    public static func upcoming(home: TimeZone, place: TimeZone, now: Date) -> OffsetChange? {
        changes(home: home, place: place, from: now, until: now.addingTimeInterval(lineLead + 1)).first { $0.at > now }
    }

    /// One notice per change, 2 days before the home day of the change at 09:00 home time; only
    /// notices still ahead of `now`, for changes within the horizon.
    public static func notices(placeId: String, home: TimeZone, place: TimeZone, now: Date,
                               horizonDays: Int = defaultHorizonDays) -> [OffsetNotice] {
        let cal = CallWindow.calendar(home)
        let until = now.addingTimeInterval(TimeInterval(horizonDays + noticeDaysBefore + 1) * 86400)
        return changes(home: home, place: place, from: now, until: until).compactMap { change in
            let day = cal.startOfDay(for: change.at)
            guard let noticeDay = cal.date(byAdding: .day, value: -noticeDaysBefore, to: day) else { return nil }
            let fire = CallWindow.instant(day: cal.startOfDay(for: noticeDay), minute: noticeHour * 60, cal: cal)
            guard fire > now, fire < now.addingTimeInterval(TimeInterval(horizonDays) * 86400) else { return nil }
            let homeDate = LocalDay.string(change.at, cal)
            return OffsetNotice(id: identifierPrefix(placeId: placeId) + homeDate, placeId: placeId,
                                change: change, homeDate: homeDate, fireDate: fire)
        }
    }
}

enum LocalDay {
    static func string(_ date: Date, _ cal: Calendar) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
