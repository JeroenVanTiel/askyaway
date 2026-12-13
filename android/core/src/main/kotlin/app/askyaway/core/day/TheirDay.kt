// Their day helpers (REQ-DAY-001, REQ-DAY-004): the 24-hour daylight band, the forecast tile times
// and the "coming up there" list. Pure functions with an injected clock. Port of DaylightBand.swift.
package app.askyaway.core.day

import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.sky.PolarState
import app.askyaway.core.sky.sunEvents
import app.askyaway.core.sky.sunPosition
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import kotlin.math.ceil

/**
 * Daylight over the next hours from the sun model (spec 8): night and day segments with the
 * sunrise and sunset that fall inside the window.
 */
data class DaylightBand(
    val start: Instant,
    val end: Instant,
    val segments: List<Segment>,
    /** Sunrises and sunsets inside the window, in time order. */
    val events: List<Event>,
    /** Set when the window has no sunrise or sunset at all (polar day or night). */
    val polar: PolarState?,
) {
    data class Segment(val start: Instant, val end: Instant, val isDay: Boolean)

    sealed interface Event {
        val at: Instant

        data class Sunrise(override val at: Instant) : Event
        data class Sunset(override val at: Instant) : Event
    }

    val firstSunrise: Instant? get() = events.firstOrNull { it is Event.Sunrise }?.at
    val firstSunset: Instant? get() = events.firstOrNull { it is Event.Sunset }?.at

    /** Position of a moment in the band, 0..1. */
    fun fraction(at: Instant): Double {
        val total = Duration.between(start, end).toMillis().toDouble()
        if (total <= 0) return 0.0
        return (Duration.between(start, at).toMillis() / total).coerceIn(0.0, 1.0)
    }

    companion object {
        /** Sunrise and sunset use zenith 90.833 degrees (sky model), so "day" is sun altitude above -0.833. */
        fun make(from: Instant, lat: Double, lon: Double, hours: Double = 24.0): DaylightBand {
            val end = from.plusMillis((hours * 3_600_000).toLong())
            val nowMs = from.toEpochMilli().toDouble()
            val found = mutableListOf<Event>()
            val seen = mutableSetOf<Double>()
            for (k in -1..ceil(hours / 24).toInt() + 1) {
                val e = sunEvents(lat, lon, nowMs + k * 86_400_000.0)
                e.sunrise?.let { if (seen.add(it)) found += Event.Sunrise(Instant.ofEpochMilli(it.toLong())) }
                e.sunset?.let { if (seen.add(it)) found += Event.Sunset(Instant.ofEpochMilli(it.toLong())) }
            }
            val events = found.filter { it.at > from && it.at < end }.sortedBy { it.at }

            val startsInDay = sunPosition(lat, lon, nowMs).altitude > -0.833
            val segments = mutableListOf<Segment>()
            var cursor = from
            var isDay = startsInDay
            for (event in events) {
                segments += Segment(cursor, event.at, isDay)
                cursor = event.at
                isDay = event is Event.Sunrise
            }
            segments += Segment(cursor, end, isDay)
            val polar = if (events.isEmpty()) (if (startsInDay) PolarState.DAY else PolarState.NIGHT) else null
            return DaylightBand(from, end, segments, events, polar)
        }
    }
}

/**
 * Forecast tile moments: four tiles 6 hours apart, the first about 3 hours ahead, each on a whole
 * local hour (at 23:40 that is 02:00, 08:00, 14:00, 20:00, as in UI example 3).
 */
object ForecastTiles {
    fun times(
        now: Instant, zone: ZoneId, count: Int = 4, step: Duration = Duration.ofHours(6), lead: Duration = Duration.ofHours(3),
    ): List<Instant> = (0 until count).map { i ->
        now.plus(lead).plus(step.multipliedBy(i.toLong())).atZone(zone).truncatedTo(ChronoUnit.HOURS).toInstant()
    }
}

/**
 * "Coming up there" (REQ-DAY-004): the next holidays and important days from place_file.days,
 * from today (local date at the place) up to [withinDays] ahead.
 */
object ComingUp {
    fun next(days: List<PlaceFile.Day>, now: Instant, zone: ZoneId, limit: Int = 3, withinDays: Int = 60): List<PlaceFile.Day> {
        val today = now.atZone(zone).toLocalDate()
        val from = today.toString()
        val to = today.plusDays(withinDays.toLong()).toString()
        return days.filter { it.date in from..to }.sortedBy { it.date }.take(limit)
    }
}
