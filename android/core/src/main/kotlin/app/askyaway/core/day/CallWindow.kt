// Call window (REQ-DAY-002) and call badge (REQ-DAY-003). Pure functions: the clock and both time
// zones are injected, so every case is table-testable; DST is handled by java.time in each zone.
// Port of the Swift CallWindow.
package app.askyaway.core.day

import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/**
 * A daily waking window in local wall-clock minutes since midnight. [end] may be at or before
 * [start] for a window that crosses midnight; [end] may be 1440 (midnight). `start == end` means
 * awake all day.
 */
data class WakingHours(val start: Int, val end: Int) {
    internal val isAllDay: Boolean get() = start == end || (start == 0 && end == 1440)

    /** True when the local minute of the day (0 until 1440) is inside the window (start inclusive, end exclusive). */
    fun contains(minute: Int): Boolean {
        if (isAllDay) return true
        if (start < end) return minute >= start && minute < end
        return minute >= start || minute < end % 1440
    }

    companion object {
        /** 07:00-23:00, the spec's default. */
        val STANDARD = WakingHours(7 * 60, 23 * 60)
    }
}

enum class CallBadge(
    /** docs/strings key; null for no badge. */
    val stringKey: String?,
) {
    GOOD_TIME("badge.good_time"), EARLY("badge.early"), LATE("badge.late"), NONE(null)
}

/** A half-open span of time [start, end). */
data class TimeSpan(val start: Instant, val end: Instant) {
    val duration: Duration get() = Duration.between(start, end)
}

sealed interface CallWindowResult {
    /** The first time both are awake within the horizon (clipped to now and to the horizon). */
    data class Window(val span: TimeSpan) : CallWindowResult

    /**
     * No shared waking hours within the horizon. [next] is the next overlap after that (only DST
     * shifts can produce one), searched up to [CallWindow.SEARCH_DAYS] ahead.
     */
    data class NoOverlap(val next: TimeSpan?) : CallWindowResult
}

object CallWindow {
    val HORIZON: Duration = Duration.ofHours(24)
    const val SEARCH_DAYS = 14

    /** The intersection of the home and place waking windows over the next 24 hours. */
    fun compute(
        now: Instant, home: ZoneId, homeHours: WakingHours, place: ZoneId, placeHours: WakingHours,
        horizon: Duration = HORIZON,
    ): CallWindowResult {
        val days = SEARCH_DAYS + 2
        val a = wakingIntervals(homeHours, home, now, days)
        val b = wakingIntervals(placeHours, place, now, days)
        val limit = now.plus(horizon)
        var first: TimeSpan? = null
        for (overlap in intersect(a, b)) {
            if (overlap.end <= now) continue
            val start = maxOf(overlap.start, now)
            if (overlap.end <= start) continue
            first = TimeSpan(start, overlap.end)
            break
        }
        val found = first ?: return CallWindowResult.NoOverlap(null)
        if (found.start < limit) return CallWindowResult.Window(TimeSpan(found.start, minOf(found.end, limit)))
        return CallWindowResult.NoOverlap(found)
    }

    /**
     * Badge for now: good time when both are awake (now inside the call window); otherwise, when the
     * place is asleep, early or late there. The place's sleep is split at its midpoint: the first
     * half is "late there", the second half "early there". Nothing when only home is asleep.
     */
    fun badge(now: Instant, home: ZoneId, homeHours: WakingHours, place: ZoneId, placeHours: WakingHours): CallBadge {
        val placeMinute = minuteOfDay(now, place)
        val placeAwake = placeHours.contains(placeMinute)
        val homeAwake = homeHours.contains(minuteOfDay(now, home))
        if (placeAwake) return if (homeAwake) CallBadge.GOOD_TIME else CallBadge.NONE
        val gapStart = placeHours.end % 1440
        val gapLength = ((placeHours.start - gapStart) % 1440 + 1440) % 1440
        val offset = ((placeMinute - gapStart) % 1440 + 1440) % 1440
        return if (offset.toDouble() < gapLength.toDouble() / 2) CallBadge.LATE else CallBadge.EARLY
    }

    internal fun minuteOfDay(at: Instant, zone: ZoneId): Int {
        val t = at.atZone(zone).toLocalTime()
        return t.hour * 60 + t.minute
    }

    /**
     * The instant a local day reaches a wall-clock minute. A time skipped by DST resolves to the
     * moment the clock jumps (02:30 on a spring-forward day is 03:00); a repeated time uses its
     * first occurrence. Minute 1440 is the next local midnight.
     */
    internal fun instant(day: LocalDate, minute: Int, zone: ZoneId): Instant {
        if (minute >= 1440) return day.plusDays(1).atStartOfDay(zone).toInstant()
        if (minute <= 0) return day.atStartOfDay(zone).toInstant()
        val local = day.atTime(LocalTime.of(minute / 60, minute % 60))
        val transition = zone.rules.getTransition(local)
        if (transition != null && transition.isGap) return transition.instant
        return local.atZone(zone).withEarlierOffsetAtOverlap().toInstant()
    }

    /** Absolute waking intervals for local days from yesterday to [days] ahead, merged and sorted. */
    internal fun wakingIntervals(hours: WakingHours, zone: ZoneId, around: Instant, days: Int): List<TimeSpan> {
        val today = around.atZone(zone).toLocalDate()
        val out = mutableListOf<TimeSpan>()
        for (i in -1..days) {
            val day = today.plusDays(i.toLong())
            val (start, end) = when {
                hours.isAllDay -> instant(day, 0, zone) to instant(day, 1440, zone)
                hours.start < hours.end -> instant(day, hours.start, zone) to instant(day, hours.end, zone)
                else -> instant(day, hours.start, zone) to instant(day.plusDays(1), hours.end % 1440, zone)
            }
            if (end > start) out += TimeSpan(start, end)
        }
        return merge(out)
    }

    internal fun merge(list: List<TimeSpan>): List<TimeSpan> {
        val merged = mutableListOf<TimeSpan>()
        for (interval in list.sortedBy { it.start }) {
            val last = merged.lastOrNull()
            if (last != null && interval.start <= last.end) {
                merged[merged.size - 1] = TimeSpan(last.start, maxOf(last.end, interval.end))
            } else {
                merged += interval
            }
        }
        return merged
    }

    /** Non-empty pairwise intersections of two sorted, merged lists, in time order. */
    internal fun intersect(a: List<TimeSpan>, b: List<TimeSpan>): List<TimeSpan> {
        var i = 0
        var j = 0
        val out = mutableListOf<TimeSpan>()
        while (i < a.size && j < b.size) {
            val start = maxOf(a[i].start, b[j].start)
            val end = minOf(a[i].end, b[j].end)
            if (end > start) out += TimeSpan(start, end)
            if (a[i].end < b[j].end) i++ else j++
        }
        return out
    }
}
