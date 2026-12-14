// Awake reminders (REQ-DAY-006): one local notification per place per home day when the call window
// opens. Planned on device from the home and place waking windows; available on every tier and not
// counted against the moment quota. Port of the Swift AwakePlanner.
package app.askyaway.core.reminders

import app.askyaway.core.day.CallWindow
import app.askyaway.core.day.WakingHours
import java.time.Duration
import java.time.Instant
import java.time.ZoneId

data class AwakeReminder(
    /** awake.<placeId>.<homeDate> */
    val id: String,
    val placeId: String,
    /** The home-local day, yyyy-MM-dd (one reminder per place per day). */
    val homeDate: String,
    /** When the call window opens. */
    val fireAt: Instant,
)

object AwakePlanner {
    /** Days planned ahead; the app replans on every foreground, refresh and settings change. */
    const val DAYS = 7

    fun identifierPrefix(placeId: String) = "awake.$placeId."

    /**
     * One reminder per home day at the moment the call window opens (both awake). A window already
     * open at [now] has opened, so today gets nothing. The call window is the intersection with the
     * home waking hours, so a reminder never fires while home is asleep.
     */
    fun plan(
        placeId: String, now: Instant, home: ZoneId, homeHours: WakingHours,
        place: ZoneId, placeHours: WakingHours, days: Int = DAYS,
    ): List<AwakeReminder> {
        val a = CallWindow.wakingIntervals(homeHours, home, now, days + 1)
        val b = CallWindow.wakingIntervals(placeHours, place, now, days + 1)
        val limit = now.plus(Duration.ofDays(days.toLong()))
        val seen = mutableSetOf<String>()
        val out = mutableListOf<AwakeReminder>()
        for (overlap in CallWindow.intersect(a, b)) {
            if (overlap.start <= now || overlap.start >= limit) continue
            if (!homeHours.contains(CallWindow.minuteOfDay(overlap.start, home))) continue
            val day = overlap.start.atZone(home).toLocalDate().toString()
            if (!seen.add(day)) continue
            out += AwakeReminder(identifierPrefix(placeId) + day, placeId, day, overlap.start)
        }
        return out
    }
}
