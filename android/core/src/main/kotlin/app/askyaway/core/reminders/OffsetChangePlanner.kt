// Time-difference changes between home and a place (REQ-DAY-007): Their day shows the next one
// within 7 days, and one local notice goes out 2 days before at 09:00 home time. Port of the Swift
// OffsetChangePlanner.
package app.askyaway.core.reminders

import app.askyaway.core.day.CallWindow
import java.time.Duration
import java.time.Instant
import java.time.ZoneId

/** Place offset minus home offset, in seconds, before and after [at]. */
data class OffsetChange(val at: Instant, val oldOffset: Int, val newOffset: Int)

data class OffsetNotice(
    /** offset.<placeId>.<homeDate of the change> */
    val id: String,
    val placeId: String,
    val change: OffsetChange,
    /** The home-local day the change happens, yyyy-MM-dd. */
    val homeDate: String,
    val fireAt: Instant,
)

object OffsetChangePlanner {
    /** Their day shows the change from this long before it. */
    val LINE_LEAD: Duration = Duration.ofDays(7)
    const val NOTICE_DAYS_BEFORE = 2
    const val NOTICE_HOUR = 9
    const val DEFAULT_HORIZON_DAYS = 60

    fun identifierPrefix(placeId: String) = "offset.$placeId."

    /** Every instant in [from, until) where a clock change on either side alters the offset. */
    fun changes(home: ZoneId, place: ZoneId, from: Instant, until: Instant): List<OffsetChange> {
        val instants = sortedSetOf<Instant>()
        for (zone in listOf(home, place)) {
            var cursor = from
            while (true) {
                val next = zone.rules.nextTransition(cursor)?.instant ?: break
                if (next >= until) break
                instants.add(next)
                cursor = next
            }
        }
        fun offset(at: Instant) = place.rules.getOffset(at).totalSeconds - home.rules.getOffset(at).totalSeconds
        return instants.mapNotNull { t ->
            val before = offset(t.minusSeconds(1))
            val after = offset(t)
            if (before == after) null else OffsetChange(t, before, after)
        }
    }

    /** The change Their day shows now: the next one within 7 days, null otherwise. */
    fun upcoming(home: ZoneId, place: ZoneId, now: Instant): OffsetChange? =
        changes(home, place, now, now.plus(LINE_LEAD).plusSeconds(1)).firstOrNull { it.at > now }

    /**
     * One notice per change, 2 days before the home day of the change at 09:00 home time; only
     * notices still ahead of [now], for changes within the horizon.
     */
    fun notices(placeId: String, home: ZoneId, place: ZoneId, now: Instant, horizonDays: Int = DEFAULT_HORIZON_DAYS): List<OffsetNotice> {
        val until = now.plus(Duration.ofDays((horizonDays + NOTICE_DAYS_BEFORE + 1).toLong()))
        val horizon = now.plus(Duration.ofDays(horizonDays.toLong()))
        return changes(home, place, now, until).mapNotNull { change ->
            val day = change.at.atZone(home).toLocalDate()
            val fire = CallWindow.instant(day.minusDays(NOTICE_DAYS_BEFORE.toLong()), NOTICE_HOUR * 60, home)
            if (fire <= now || fire >= horizon) return@mapNotNull null
            OffsetNotice(identifierPrefix(placeId) + day.toString(), placeId, change, day.toString(), fire)
        }
    }
}
