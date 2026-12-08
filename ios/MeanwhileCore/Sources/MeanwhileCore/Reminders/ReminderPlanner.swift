// Important-day reminders as local notifications (REQ-DAY-005): 3 days before and on the day of each
// `days[]` entry with kind important_day, at 09:00 home time. Planned on device from the place file,
// available on every tier.
import Foundation

public struct ImportantDayReminder: Equatable, Sendable {
    /// Stable notification identifier: reminder.<placeId>.<date>.<daysBefore>.
    public var id: String
    public var placeId: String
    /// The day's local date at the place, yyyy-MM-dd.
    public var date: String
    public var nameKey: String
    public var nameLocal: String?
    public var nameEn: String?
    /// 3 or 0.
    public var daysBefore: Int
    public var fireDate: Date
}

public enum ReminderPlanner {
    public static let hour = 9
    public static let offsets = [3, 0]

    public static func identifierPrefix(placeId: String) -> String { "reminder.\(placeId)." }

    /// Reminders still ahead of `now`, in fire order.
    public static func plan(placeId: String, days: [PlaceFile.Day], homeTimeZone: TimeZone,
                            now: Date) -> [ImportantDayReminder] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = homeTimeZone
        var reminders: [ImportantDayReminder] = []
        for day in days where day.kind == "important_day" {
            let parts = day.date.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { continue }
            for offset in offsets {
                var components = DateComponents(year: parts[0], month: parts[1], day: parts[2] - offset, hour: hour)
                components.timeZone = homeTimeZone
                guard let fire = calendar.date(from: components), fire > now else { continue }
                reminders.append(ImportantDayReminder(
                    id: identifierPrefix(placeId: placeId) + "\(day.date).\(offset)", placeId: placeId, date: day.date,
                    nameKey: day.nameKey, nameLocal: day.nameLocal, nameEn: day.nameEn, daysBefore: offset, fireDate: fire))
            }
        }
        return reminders.sorted { $0.fireDate < $1.fireDate }
    }
}
