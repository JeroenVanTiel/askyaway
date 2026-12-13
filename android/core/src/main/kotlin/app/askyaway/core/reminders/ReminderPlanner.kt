// Important-day reminders as local notifications (REQ-DAY-005): 3 days before and on the day of each
// `days[]` entry with kind important_day, at 09:00 home time. Planned on device from the place file,
// available on every tier. Port of the Swift ReminderPlanner.
package app.askyaway.core.reminders

import app.askyaway.core.placefile.PlaceFile
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

data class ImportantDayReminder(
    /** Stable notification identifier: reminder.<placeId>.<date>.<daysBefore>. */
    val id: String,
    val placeId: String,
    /** The day's local date at the place, yyyy-MM-dd. */
    val date: String,
    val nameKey: String,
    val nameLocal: String?,
    val nameEn: String?,
    /** 3 or 0. */
    val daysBefore: Int,
    val fireAt: Instant,
)

object ReminderPlanner {
    const val HOUR = 9
    val OFFSETS = listOf(3, 0)

    fun identifierPrefix(placeId: String) = "reminder.$placeId."

    /** Reminders still ahead of [now], in fire order. */
    fun plan(placeId: String, days: List<PlaceFile.Day>, homeZone: ZoneId, now: Instant): List<ImportantDayReminder> {
        val out = mutableListOf<ImportantDayReminder>()
        for (day in days) {
            if (day.kind != "important_day") continue
            val date = runCatching { LocalDate.parse(day.date) }.getOrNull() ?: continue
            for (offset in OFFSETS) {
                val fire = date.minusDays(offset.toLong()).atTime(HOUR, 0).atZone(homeZone).toInstant()
                if (fire <= now) continue
                out += ImportantDayReminder(
                    "${identifierPrefix(placeId)}${day.date}.$offset", placeId, day.date,
                    day.nameKey, day.nameLocal, day.nameEn, offset, fire,
                )
            }
        }
        return out.sortedBy { it.fireAt }
    }
}
