// The local notifications the app schedules (port of MomentCenter.rescheduleReminders): important-day
// reminders (REQ-DAY-005), awake reminders (REQ-DAY-006) and time-difference notices (REQ-DAY-007).
// All local, all tiers, none counted against the moment quota. The plan is replaced as a whole on
// every refresh and settings change; the nearest MAX_PENDING are kept.
package app.askyaway.core.reminders

import app.askyaway.core.day.DayText
import app.askyaway.core.day.OffsetText
import app.askyaway.core.day.WakingHours
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.places.Place
import app.askyaway.core.settings.Settings
import java.time.Instant
import java.time.ZoneId

data class LocalNotice(
    /** reminder.…, awake.… or offset.…, stable for the same plan. */
    val id: String,
    val placeId: String,
    val title: String,
    val body: String,
    val fireAt: Instant,
)

object LocalNotices {
    const val MAX_PENDING = 60
    const val IMPORTANT_DAY = "important_day"
    const val OFFSET_CHANGE = "offset_change"

    fun plan(
        places: List<Place>, files: Map<String, PlaceFile>, settings: Settings, home: ZoneId, now: Instant, text: DayText,
    ): List<LocalNotice> {
        val homeHours = settings.defaultWakingWindow.let { WakingHours(it.start, it.end) }
        val out = mutableListOf<LocalNotice>()
        for (place in places) {
            val zone = ZoneId.of(place.city.tz)
            val file = files[place.city.id]
            if (settings.notifies(IMPORTANT_DAY) && file != null) {
                for (r in ReminderPlanner.plan(place.id, file.days, home, now)) {
                    val day = text.optional(r.nameKey) ?: r.nameLocal ?: r.nameEn ?: ""
                    val args = mapOf("day" to day, "name" to place.name, "city" to place.city.name)
                    val body = text.text(if (r.daysBefore == 0) "remind.today" else "remind.in_3_days", args)
                    out += LocalNotice(r.id, place.id, day, body, r.fireAt)
                }
            }
            if (place.awakeReminder) {
                val body = text.optional("awake.body", mapOf("name" to place.name)) ?: text.text("badge.good_time")
                val placeHours = place.wakingWindow(settings.defaultWakingWindow).let { WakingHours(it.start, it.end) }
                for (r in AwakePlanner.plan(place.id, now, home, homeHours, zone, placeHours)) {
                    out += LocalNotice(r.id, place.id, place.name, body, r.fireAt)
                }
            }
            if (settings.notifies(OFFSET_CHANGE)) {
                for (n in OffsetChangePlanner.notices(place.id, home, zone, now)) {
                    val title = text.optional("offset.notice_title") ?: place.name
                    out += LocalNotice(n.id, place.id, title, OffsetText.line(n.change, place.name, home, text), n.fireAt)
                }
            }
        }
        return out.sortedBy { it.fireAt }.take(MAX_PENDING)
    }
}
