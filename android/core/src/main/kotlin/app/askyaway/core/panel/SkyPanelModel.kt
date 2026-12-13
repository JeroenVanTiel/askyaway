// Everything one sky panel shows (REQ-SKY-001, REQ-SKY-002, REQ-DAY-003, NFR-005), computed from a
// place, its cached place file and an injected clock. Pure: no I/O, no Android. Port of the Swift
// SkyPanelModel; copy comes from an injected catalogue lookup.
package app.askyaway.core.panel

import app.askyaway.core.day.CallBadge
import app.askyaway.core.day.CallWindow
import app.askyaway.core.day.WakingHours
import app.askyaway.core.placefile.FetchPolicy
import app.askyaway.core.placefile.PlaceFile
import app.askyaway.core.placefile.PlaceSky
import app.askyaway.core.placefile.WeatherSummary
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.sky.SkyExpected
import app.askyaway.core.sky.SkyLand
import app.askyaway.core.sky.parseISO8601Millis
import java.time.Duration
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.ZoneId
import kotlin.math.abs

@Serializable
enum class TemperatureUnit {
    @SerialName("celsius") CELSIUS,
    @SerialName("fahrenheit") FAHRENHEIT,
}

/** "27°" / "−1°" as in the UI examples: whole degrees, a true minus sign, no unit letter. */
object TemperatureFormat {
    fun degrees(celsius: Double, unit: TemperatureUnit): Int {
        val value = if (unit == TemperatureUnit.CELSIUS) celsius else celsius * 9 / 5 + 32
        // Round half away from zero, like Swift's rounded().
        val r = if (value < 0) -(-value + 0.5).toLong().toInt() else (value + 0.5).toLong().toInt()
        return if (r == 0) 0 else r
    }

    fun string(celsius: Double, unit: TemperatureUnit): String {
        val d = degrees(celsius, unit)
        return if (d < 0) "−${-d}°" else "$d°"
    }
}

/** "23:40" in the given zone: always 24-hour (REQ-SKY-001). */
fun clock(at: Instant, zone: ZoneId): String {
    val t = at.atZone(zone)
    return "%02d:%02d".format(t.hour, t.minute)
}

data class SkyPanelModel(
    val id: String,
    val name: String,
    val city: String,
    /** HH:mm in the place's zone. */
    val time: String,
    /** "27°", null before the first place file. */
    val temperature: String?,
    /** Status line from the caption key, empty when the catalogue has no text. */
    val summary: String,
    val badge: CallBadge,
    /** The stale label when generated_at is older than 12 h and the catalogue has the key. */
    val staleLabel: String?,
    val isStale: Boolean,
    val sky: SkyExpected,
    /** "Name, City, HH:mm, N degrees, summary". */
    val accessibilityLabel: String,
    val land: SkyLand,
    /** Seed for the sky's random draws: the city id. */
    val seed: Long,
) {
    companion object {
        const val STALE_LABEL_KEY = "sky.updated_ago"

        /**
         * @param lookup catalogue lookup returning null for an unknown key (so no raw key is shown).
         * @param spokenTemperature "27 degrees Celsius" for TalkBack, from whole degrees in [unit].
         */
        fun make(
            id: String, name: String, city: PlaceCity, file: PlaceFile?, now: Instant, unit: TemperatureUnit,
            home: ZoneId, homeHours: WakingHours, placeHours: WakingHours,
            lookup: (String, Map<String, String>) -> String?, spokenTemperature: (Int, TemperatureUnit) -> String,
            policy: FetchPolicy = FetchPolicy(),
        ): SkyPanelModel {
            val sky = file?.let { runCatching { PlaceSky.sky(it, now) }.getOrNull() } ?: PlaceSky.clearSky(city, now)
            val badge = CallWindow.badge(now, home, homeHours, ZoneId.of(city.tz), placeHours)
            return make(
                id, name, city, now, sky, tempC = file?.let { currentTemperature(it, now) },
                summaryKey = file?.let { WeatherSummary.key(it, now, sky) }, generatedAt = file?.generatedAt,
                unit = unit, badge = badge, lookup = lookup, spokenTemperature = spokenTemperature, policy = policy,
            )
        }

        fun make(
            id: String, name: String, city: PlaceCity, now: Instant, sky: SkyExpected, tempC: Double?,
            summaryKey: String?, generatedAt: Instant?, unit: TemperatureUnit, badge: CallBadge,
            lookup: (String, Map<String, String>) -> String?, spokenTemperature: (Int, TemperatureUnit) -> String,
            policy: FetchPolicy = FetchPolicy(),
        ): SkyPanelModel {
            val time = clock(now, ZoneId.of(city.tz))
            val summary = summaryKey?.let { lookup(it, emptyMap()) } ?: ""
            val stale = generatedAt?.let { policy.isStale(it, now) } ?: false
            val staleLabel = if (stale) {
                lookup(STALE_LABEL_KEY, mapOf("hours" to Duration.between(generatedAt, now).toHours().toString()))
            } else null
            val spoken = listOfNotNull(name, city.name, time, tempC?.let { spokenTemperature(TemperatureFormat.degrees(it, unit), unit) }, summary)
                .filter { it.isNotEmpty() }
                .joinToString(", ")
            return SkyPanelModel(
                id = id, name = name, city = city.name, time = time,
                temperature = tempC?.let { TemperatureFormat.string(it, unit) }, summary = summary, badge = badge,
                staleLabel = staleLabel, isStale = stale, sky = sky, accessibilityLabel = spoken, land = city.skyLand, seed = city.skySeed,
            )
        }

        /** The nearest hourly temperature when the file covers now (within 90 min), else `now.temp_c`. */
        fun currentTemperature(file: PlaceFile, now: Instant): Double {
            val hour = PlaceSky.nearestHour(file, now)
            val t = hour?.let { parseISO8601Millis(it.t) }
            if (hour != null && t != null && abs(t - now.toEpochMilli()) <= 90 * 60 * 1000.0) return hour.tempC
            return file.now.tempC
        }
    }
}
