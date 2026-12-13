// Sky-model inputs from a cached place file at any moment, so the sky stays right offline (NFR-006).
// Port of the Swift PlaceSky: weather and temperature from the nearest hourly entry, gusts from
// `now` (hourly carries no gusts in v1, spec 8.1), sun and moon from the clock.
package app.askyaway.core.placefile

import app.askyaway.core.places.PlaceCity
import app.askyaway.core.sky.SkyExpected
import app.askyaway.core.sky.SkyInputs
import app.askyaway.core.sky.computeSky
import app.askyaway.core.sky.formatISO8601Seconds
import app.askyaway.core.sky.parseISO8601Millis
import java.time.Instant
import kotlin.math.abs

object PlaceSky {
    /** The hourly entry closest to [at]; null when the file has no hourly data. */
    fun nearestHour(file: PlaceFile, at: Instant): PlaceFile.Hour? {
        val target = at.toEpochMilli().toDouble()
        return file.hourly.minByOrNull { abs((parseISO8601Millis(it.t) ?: Double.POSITIVE_INFINITY) - target) }
    }

    fun inputs(file: PlaceFile, at: Instant): SkyInputs {
        val time = isoString(at)
        val hour = nearestHour(file, at)
        if (hour != null) {
            return SkyInputs(
                lat = file.city.lat, lon = file.city.lon, timeUtc = time,
                cloudCover = hour.cloudCover.toDouble(), precipMm = hour.precipMm,
                snowfallCm = hour.snowfallCm ?: 0.0, wmoCode = hour.wmoCode,
                windGustKmh = file.now.windGustKmh, tempC = hour.tempC,
            )
        }
        val now = file.now
        return SkyInputs(
            lat = file.city.lat, lon = file.city.lon, timeUtc = time,
            cloudCover = now.cloudCover.toDouble(), precipMm = now.precipMm ?: 0.0,
            snowfallCm = now.snowfallCm ?: 0.0, wmoCode = now.wmoCode,
            windGustKmh = now.windGustKmh, tempC = now.tempC,
        )
    }

    fun sky(file: PlaceFile, at: Instant): SkyExpected = computeSky(inputs(file, at))

    /** A clear sky for a city with no place file yet (e.g. the onboarding preview). */
    fun clearSky(city: PlaceCity, at: Instant): SkyExpected = computeSky(
        SkyInputs(lat = city.lat, lon = city.lon, timeUtc = isoString(at), cloudCover = 0.0, precipMm = 0.0, snowfallCm = 0.0, wmoCode = 0),
    )

    /** Whole seconds, like the Swift and TypeScript callers. */
    fun isoString(at: Instant): String = formatISO8601Seconds(at.epochSecond * 1000.0)
}
