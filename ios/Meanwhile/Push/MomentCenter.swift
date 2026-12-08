import Foundation
import MeanwhileKit

/// Decides which moments notify (MomentPolicy, REQ-MOM-003), builds the notification text on the
/// device (REQ-MOM-002), schedules important-day reminders (REQ-DAY-005) and keeps the ledger of
/// suppressed moments for Their day. Permission is asked only when something is ready (REQ-MOM-004).
@MainActor
final class MomentCenter {
    static let ledgerKey = "moments.ledger"
    /// Moments older than this are not notified (Their day shows the last 7 days).
    static let maxAge: TimeInterval = 7 * 86400
    /// iOS keeps at most 64 pending local notifications per app.
    static let maxPendingReminders = 60

    struct Context {
        var places: [Place]
        var files: [String: PlaceFile]
        var premium: Bool
        var isEnabled: (String) -> Bool
        var homeTimeZone: TimeZone
        var now: Date
        var homeHours: WakingHours = .standard
        var placeHours: (Place) -> WakingHours = { _ in .standard }
    }

    /// Local notifications this center owns and replaces on every reschedule.
    static let localPrefixes = ["reminder.", "awake.", "offset."]

    let notifications: NotificationCenterClient
    let permission: PermissionCoordinator
    private let defaults: UserDefaults
    private(set) var ledger: MomentLedger

    init(defaults: UserDefaults, notifications: NotificationCenterClient) {
        self.defaults = defaults
        self.notifications = notifications
        self.permission = PermissionCoordinator(center: notifications)
        ledger = defaults.data(forKey: Self.ledgerKey).flatMap { try? JSONDecoder().decode(MomentLedger.self, from: $0) }
            ?? MomentLedger()
    }

    // MARK: Moments

    /// A push for one city: every place in that city gets the moment.
    func process(push: PushPayload, context: Context) async {
        let file = context.files[push.cityId]
        let at = file?.moments.first { $0.id == push.momentId }.flatMap { parseISO8601Millis($0.at) }
            .map { Date(timeIntervalSince1970: $0 / 1000) } ?? context.now
        let candidates = context.places.filter { $0.cityId == push.cityId }.map {
            MomentCandidate(placeId: $0.id.uuidString, cityId: push.cityId, momentId: push.momentId, type: push.type,
                            severity: push.severity, at: at)
        }
        await process(candidates, context: context)
    }

    /// Moments found in refreshed place files (a push may have been missed). Only moments after the
    /// place was added and within the last 7 days.
    func processPlaceFiles(context: Context) async {
        var candidates: [MomentCandidate] = []
        for place in context.places {
            guard let file = context.files[place.cityId] else { continue }
            for m in file.moments {
                guard let ms = parseISO8601Millis(m.at), let severity = MomentSeverity(rawValue: m.severity) else { continue }
                let at = Date(timeIntervalSince1970: ms / 1000)
                guard at >= place.createdAt, context.now.timeIntervalSince(at) <= Self.maxAge else { continue }
                candidates.append(MomentCandidate(placeId: place.id.uuidString, cityId: place.cityId, momentId: m.id,
                                                  type: m.type, severity: severity, at: at))
            }
        }
        await process(candidates, context: context)
    }

    private func process(_ candidates: [MomentCandidate], context: Context) async {
        let policy = MomentPolicy(homeTimeZone: context.homeTimeZone)
        for candidate in candidates.sorted(by: { $0.at < $1.at }) {
            let decision = ledger.process(candidate, premium: context.premium,
                                          typeEnabled: context.isEnabled(candidate.type), now: context.now, policy: policy)
            guard decision == .notify,
                  let place = context.places.first(where: { $0.id.uuidString == candidate.placeId }),
                  let text = Self.text(for: candidate, place: place, file: context.files[candidate.cityId]) else { continue }
            guard await permission.ensureAuthorized() else { continue }
            await notifications.add(LocalNotification(
                id: "moment.\(candidate.placeId).\(candidate.momentId)", title: text.title, body: text.body, fireDate: nil,
                userInfo: ["kind": "moment", "placeId": candidate.placeId, "momentId": candidate.momentId]))
        }
        ledger.prune(now: context.now)
        save()
    }

    static func text(for candidate: MomentCandidate, place: Place, file: PlaceFile?) -> MomentText? {
        var holiday: String?
        if candidate.type == "holiday_tomorrow", let file, let tz = TimeZone(identifier: place.cityTimeZone) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = tz
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: candidate.at) ?? candidate.at
            let f = DateFormatter()
            f.calendar = calendar
            f.timeZone = tz
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd"
            if let day = file.days.first(where: { $0.date == f.string(from: tomorrow) }) {
                holiday = Copy.optional(day.nameKey) ?? day.nameLocal ?? day.nameEn
            }
        }
        return MomentText.make(type: candidate.type, name: place.name, city: place.cityName, holiday: holiday) {
            Copy.optional($0, $1)
        }
    }

    /// Moments for this place that were not notified, for the line in Their day.
    func suppressed(placeId: UUID, now: Date) -> [MomentRecord] {
        ledger.suppressed(placeId: placeId.uuidString, since: now.addingTimeInterval(-Self.maxAge))
            .filter { $0.suppressed != .duplicate }
    }

    func forget(placeId: UUID) {
        ledger.remove(placeId: placeId.uuidString)
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(ledger) { defaults.set(data, forKey: Self.ledgerKey) }
    }

    // MARK: Important-day reminders

    /// Replaces all pending reminders with the plan from the current place files.
    /// Important-day reminders (REQ-DAY-005), awake reminders (REQ-DAY-006) and offset-change notices
    /// (REQ-DAY-007), all local, all tiers, none counted against the moment quota. Replaced as a whole
    /// on every call; the nearest 60 are kept (iOS keeps 64 pending per app).
    func rescheduleReminders(context: Context) async {
        let existing = await notifications.pendingIdentifiers().filter { id in Self.localPrefixes.contains { id.hasPrefix($0) } }
        var planned: [LocalNotification] = []
        for place in context.places {
            let placeId = place.id.uuidString
            let tz = place.city.timeZone
            if context.isEnabled("important_day"), let file = context.files[place.cityId] {
                for reminder in ReminderPlanner.plan(placeId: placeId, days: file.days,
                                                     homeTimeZone: context.homeTimeZone, now: context.now) {
                    let day = Copy.optional(reminder.nameKey) ?? reminder.nameLocal ?? reminder.nameEn ?? ""
                    let args = ["day": day, "name": place.name, "city": place.cityName]
                    let body = Copy.optional(reminder.daysBefore == 0 ? Copy.Keys.reminderToday : Copy.Keys.reminderSoon, args) ?? ""
                    planned.append(LocalNotification(id: reminder.id, title: day, body: body, fireDate: reminder.fireDate,
                                                     userInfo: ["kind": "reminder", "placeId": placeId]))
                }
            }
            if place.awakeReminder {
                let body = Copy.optional(Copy.Keys.awakeBody, ["name": place.name]) ?? Copy.text("badge.good_time")
                for reminder in AwakePlanner.plan(placeId: placeId, now: context.now, home: context.homeTimeZone,
                                                  homeHours: context.homeHours, place: tz,
                                                  placeHours: context.placeHours(place)) {
                    planned.append(LocalNotification(id: reminder.id, title: place.name, body: body, fireDate: reminder.fireDate,
                                                     userInfo: ["kind": "awake", "placeId": placeId]))
                }
            }
            if context.isEnabled(OffsetText.preferenceType) {
                for notice in OffsetChangePlanner.notices(placeId: placeId, home: context.homeTimeZone, place: tz, now: context.now) {
                    let body = OffsetText.line(notice.change, name: place.name, homeTimeZone: context.homeTimeZone)
                    planned.append(LocalNotification(id: notice.id, title: Copy.optional(Copy.Keys.offsetTitle) ?? place.name,
                                                     body: body, fireDate: notice.fireDate,
                                                     userInfo: ["kind": "offset", "placeId": placeId]))
                }
            }
        }
        planned.sort { ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture) }
        planned = Array(planned.prefix(Self.maxPendingReminders))
        notifications.removePending(existing)
        guard !planned.isEmpty, await permission.ensureAuthorized() else { return }
        for notification in planned { await notifications.add(notification) }
    }
}
