// `wx.<condition>.<intensity>.<day|night>` caption keys, a port of pipeline/src/summary-key.ts and the
// Swift WeatherSummary. The place file only carries `now.summary_key`; later moments derive the key
// from the nearest hour so the caption always matches the sky drawn for that moment.
package app.askyaway.core.placefile

import app.askyaway.core.sky.SkyExpected
import java.time.Duration
import java.time.Instant

object WeatherSummary {
    /** `now.summary_key` describes the weather at `generated_at`; it is used within this window. */
    val NOW_WINDOW: Duration = Duration.ofMinutes(30)

    fun key(file: PlaceFile, at: Instant, sky: SkyExpected? = null): String {
        if (Duration.between(file.generatedAt, at).abs() < NOW_WINDOW) return file.now.summaryKey
        val hour = PlaceSky.nearestHour(file, at) ?: return file.now.summaryKey
        val s = sky ?: runCatching { PlaceSky.sky(file, at) }.getOrNull() ?: return file.now.summaryKey
        return key(hour.wmoCode, isDay = s.sunAltitudeDeg > -0.833)
    }

    private val codes: Map<Int, Pair<String, String>> = mapOf(
        0 to ("clear" to "none"), 1 to ("clear" to "none"), 2 to ("partly_cloudy" to "none"), 3 to ("overcast" to "none"),
        45 to ("fog" to "none"), 48 to ("fog" to "none"),
        51 to ("drizzle" to "light"), 53 to ("drizzle" to "moderate"), 55 to ("drizzle" to "heavy"),
        56 to ("drizzle" to "light"), 57 to ("drizzle" to "heavy"),
        61 to ("rain" to "light"), 63 to ("rain" to "moderate"), 65 to ("rain" to "heavy"),
        66 to ("rain" to "light"), 67 to ("rain" to "heavy"),
        71 to ("snow" to "light"), 73 to ("snow" to "moderate"), 75 to ("snow" to "heavy"), 77 to ("snow" to "light"),
        80 to ("rain" to "light"), 81 to ("rain" to "moderate"), 82 to ("rain" to "heavy"),
        85 to ("snow" to "light"), 86 to ("snow" to "heavy"),
        95 to ("thunderstorm" to "none"), 96 to ("thunderstorm" to "none"), 99 to ("thunderstorm" to "none"),
    )

    /** Codes WMO 4677 defines but Open-Meteo never sends: fall back on the code's family. */
    private fun family(code: Int): Pair<String, String> = when (code) {
        in 40..49, in 10..19 -> "fog" to "none"
        in 50..59 -> "drizzle" to "moderate"
        in 60..69 -> "rain" to "moderate"
        in 70..79 -> "snow" to "moderate"
        in 80..84 -> "rain" to "moderate"
        in 85..89 -> "snow" to "moderate"
        in 90..99 -> "thunderstorm" to "none"
        else -> "overcast" to "none"
    }

    fun key(wmoCode: Int, isDay: Boolean): String {
        val (condition, intensity) = codes[wmoCode] ?: family(wmoCode)
        return "wx.$condition.$intensity.${if (isDay) "day" else "night"}"
    }
}
