// Everything Their day shows (UI example 3; REQ-DAY-001, REQ-DAY-002, REQ-DAY-004, REQ-DAY-007),
// computed from a place, its cached place file, the home settings and an injected clock. Pure: no
// I/O, no Android. Port of the Swift TheirDayModel; words the JVM cannot make come from [DayText].
package app.askyaway.core.day

import app.askyaway.core.panel.SkyPanelModel
import app.askyaway.core.panel.TemperatureFormat
import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.panel.clock
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.placefile.PlaceSky
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.reminders.OffsetChange
import app.askyaway.core.reminders.OffsetChangePlanner
import app.askyaway.core.sky.SkyExpected
import app.askyaway.core.sky.SkyLand
import app.askyaway.core.sky.parseISO8601Millis
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.abs

/** Copy and locale words for the screens: the catalogue plus what only the platform can say. */
class DayText(
    val locale: Locale,
    /** Catalogue lookup returning null for an unknown key. */
    val lookup: (String, Map<String, String>) -> String?,
    /** "27 degrees Celsius" for TalkBack, from whole degrees in the unit. */
    val spokenTemperature: (Int, TemperatureUnit) -> String,
    /** "today", "tomorrow" or a medium date for [at], relative to now in the zone, for use mid-sentence. */
    val relativeDay: (at: Instant, now: Instant, zone: ZoneId) -> String,
) {
    fun optional(key: String, args: Map<String, String> = emptyMap()) = lookup(key, args)
    fun text(key: String, args: Map<String, String> = emptyMap()) = lookup(key, args) ?: ""

    /** Weekday name in the zone, capitalised ("Sunday"). */
    fun weekday(at: Instant, zone: ZoneId): String =
        DateTimeFormatter.ofPattern("EEEE", locale).format(at.atZone(zone)).replaceFirstChar { it.titlecase(locale) }

    /** "Mon 30 Nov" for a yyyy-MM-dd local date. */
    fun shortDay(localDate: String): String = runCatching {
        DateTimeFormatter.ofPattern("EEE d MMM", locale).format(LocalDate.parse(localDate))
    }.getOrDefault(localDate)

    fun countryName(code: String): String = Locale("", code).getDisplayCountry(locale).ifEmpty { code }

    /** "Cebu City, Philippines". */
    fun cityAndCountry(city: PlaceCity) = "${city.name}, ${countryName(city.country)}"

    /** "07:00–16:00" (en dash). */
    fun range(span: TimeSpan, zone: ZoneId) = "${clock(span.start, zone)}–${clock(span.end, zone)}"
}

/** Copy for a time-difference change: "From Sunday, Lena is 1h ahead instead of 2h ahead." */
object OffsetText {
    const val LINE_KEY = "offset.change"

    fun line(change: OffsetChange, name: String, home: ZoneId, text: DayText): String {
        val new = phrase(change.newOffset, text)
        val old = phrase(change.oldOffset, text)
        if (new != null && old != null) {
            val day = DateTimeFormatter.ofPattern("EEEE", text.locale).format(change.at.atZone(home))
            text.optional(LINE_KEY, mapOf("day" to day, "name" to name, "new" to new, "old" to old))?.let { return it }
        }
        return "$name: ${signed(change.oldOffset, text.locale)} → ${signed(change.newOffset, text.locale)}"
    }

    /** "6h ahead", "6h behind", "same time as you". */
    fun phrase(offset: Int, text: DayText): String? = when {
        offset == 0 -> text.optional("offset.same")
        else -> text.optional(if (offset > 0) "offset.ahead" else "offset.behind", mapOf("hours" to hours(offset, text.locale)))
    }

    /** Absolute hours: "6", "5.5", "5,75". */
    fun hours(offset: Int, locale: Locale): String =
        NumberFormat.getNumberInstance(locale).apply { maximumFractionDigits = 2; minimumFractionDigits = 0 }
            .format(abs(offset) / 3600.0)

    fun signed(offset: Int, locale: Locale) = (if (offset < 0) "−" else "+") + hours(offset, locale) + " h"
}

data class TheirDayModel(
    val name: String,
    val cityLine: String,
    val time: String,
    /** "Sunday · 27° · Rainy tonight". */
    val bottomLine: String,
    val sky: SkyExpected,
    val headerAccessibilityLabel: String,
    val band: DaylightBand,
    val ticks: List<Tick>,
    val sunrise: String?,
    val sunset: String?,
    val theirTimeCaption: String?,
    val yourTimeCaption: String?,
    /** Call window position on the bars (0..1), null when there is none in the next 24 h. */
    val callWindowSpan: ClosedFloatingPointRange<Double>?,
    val callLine: CallLine,
    /** A time-difference change within 7 days (REQ-DAY-007), else null. */
    val offsetLine: String?,
    val tiles: List<Tile>,
    val comingUpTitle: String,
    val comingUp: List<DayRow>,
    val land: SkyLand,
    /** Seed for the sky's random draws: the city id. */
    val seed: Long,
) {
    data class Tick(
        val fraction: Double,
        /** Place-local time ("00:00") above their bar. */
        val placeLabel: String,
        /** The same instant in home time ("17:00") below your bar. */
        val homeLabel: String,
    )

    data class Tile(val at: Instant, val time: String, val temperature: String?, val sky: SkyExpected, val accessibilityLabel: String)

    data class DayRow(val date: String, val dayLabel: String, val name: String, val kind: String?)

    sealed interface CallLine {
        /** One sentence from the catalogue. */
        data class Sentence(val text: String) : CallLine
        /** Two lines: no shared hours today over the next shared hours, or a title over a detail. */
        data class Titled(val title: String, val detail: String) : CallLine
        data object None : CallLine
    }

    companion object {
        fun make(
            name: String, city: PlaceCity, file: PlaceFile?, now: Instant, unit: TemperatureUnit,
            home: ZoneId, homeHours: WakingHours, placeHours: WakingHours, text: DayText,
        ): TheirDayModel {
            val zone = ZoneId.of(city.tz)
            val panel = SkyPanelModel.make(
                id = "", name = name, city = city, file = file, now = now, unit = unit, home = home,
                homeHours = homeHours, placeHours = placeHours, lookup = text.lookup, spokenTemperature = text.spokenTemperature,
            )
            val bottom = listOfNotNull(text.weekday(now, zone), panel.temperature, panel.summary.ifEmpty { null }).joinToString(" · ")

            // Daylight band and ticks at place-local hours 00, 06, 12, 18.
            val band = DaylightBand.make(now, city.lat, city.lon)
            val ticks = mutableListOf<Tick>()
            var t = now.atZone(zone).truncatedTo(ChronoUnit.HOURS).plusHours(1).toInstant()
            while (t < band.end) {
                val local = t.atZone(zone)
                if (local.hour % 6 == 0 && local.minute == 0) ticks += Tick(band.fraction(t), clock(t, zone), clock(t, home))
                t = t.plusSeconds(3600)
            }
            val sunrise = band.firstSunrise?.let { clock(it, zone) }
            val sunset = band.firstSunset?.let { clock(it, zone) }
            val theirCaption = if (sunrise != null && sunset != null) {
                text.optional("theirday.their_time", mapOf("sunrise" to sunrise, "sunset" to sunset))
            } else null

            // Call window (REQ-DAY-002), shown in home time.
            var span: ClosedFloatingPointRange<Double>? = null
            val callLine: CallLine = when (val w = CallWindow.compute(now, home, homeHours, zone, placeHours)) {
                is CallWindowResult.Window -> {
                    span = band.fraction(w.span.start)..band.fraction(w.span.end)
                    val day = text.relativeDay(w.span.start, now, home)
                    val range = text.range(w.span, home)
                    text.optional("theirday.call_window", mapOf("day" to day, "range" to range))?.let { CallLine.Sentence(it) }
                        ?: CallLine.Titled(text.text("badge.good_time"), "$day $range")
                }
                is CallWindowResult.NoOverlap -> {
                    val none = text.optional("theirday.no_overlap")
                    val next = w.next?.let {
                        text.optional("theirday.next_overlap", mapOf("day" to text.relativeDay(it.start, now, home), "range" to text.range(it, home)))
                    }
                    when {
                        none != null && next != null -> CallLine.Titled(none, next)
                        else -> (none ?: next)?.let { CallLine.Sentence(it) } ?: CallLine.None
                    }
                }
            }

            val offsetLine = OffsetChangePlanner.upcoming(home, zone, now)?.let { OffsetText.line(it, name, home, text) }

            // Forecast tiles (REQ-DAY-001): 4 at 6-hour steps, sky from PlaceSky.
            val tiles = ForecastTiles.times(now, zone).map { at ->
                val sky = file?.let { runCatching { PlaceSky.sky(it, at) }.getOrNull() } ?: PlaceSky.clearSky(city, at)
                val tempC = file?.let { tileTemperature(it, at) }
                val time = clock(at, zone)
                val label = listOfNotNull(time, tempC?.let { text.spokenTemperature(TemperatureFormat.degrees(it, unit), unit) }).joinToString(", ")
                Tile(at, time, tempC?.let { TemperatureFormat.string(it, unit) }, sky, label)
            }

            // Coming up there (REQ-DAY-004).
            val rows = ComingUp.next(file?.days ?: emptyList(), now, zone).map { day ->
                DayRow(
                    date = day.date, dayLabel = text.shortDay(day.date),
                    name = text.optional(day.nameKey) ?: day.nameLocal ?: day.nameEn ?: "",
                    kind = text.optional(if (day.kind == "public_holiday") "theirday.kind.public_holiday" else "theirday.kind.important_day"),
                )
            }

            return TheirDayModel(
                name = name, cityLine = text.cityAndCountry(city), time = panel.time, bottomLine = bottom, sky = panel.sky,
                headerAccessibilityLabel = panel.accessibilityLabel, band = band, ticks = ticks, sunrise = sunrise, sunset = sunset,
                theirTimeCaption = theirCaption, yourTimeCaption = text.optional("theirday.your_time"), callWindowSpan = span,
                callLine = callLine, offsetLine = offsetLine, tiles = tiles, comingUpTitle = text.text("day.coming_up"),
                comingUp = rows, land = city.skyLand, seed = city.skySeed,
            )
        }

        /** The hourly temperature at a tile time; null when the file does not cover it (within 90 min). */
        fun tileTemperature(file: PlaceFile, at: Instant): Double? {
            val hour = PlaceSky.nearestHour(file, at) ?: return null
            val t = parseISO8601Millis(hour.t) ?: return null
            return if (abs(t - at.toEpochMilli()) <= 90 * 60 * 1000.0) hour.tempC else null
        }
    }
}
