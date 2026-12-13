// NOAA solar position in IEEE double precision. Port of packages/sky-model/src/sun.ts (via Swift).
// Altitude includes the NOAA refraction correction. Sunrise/sunset use zenith 90.833 degrees.
// Kotlin's Double `%` truncates like JavaScript's, as the reference expects.
package app.askyaway.core.sky

import kotlin.math.PI
import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.tan

internal const val RAD = PI / 180
internal const val DEG = 180 / PI
internal const val MS_PER_DAY = 86_400_000.0
private const val UNIX_EPOCH_JD = 2440587.5

data class SunPosition(
    /** Degrees above the horizon, refraction-corrected. */
    val altitude: Double,
    /** Degrees clockwise from north, [0, 360). */
    val azimuth: Double,
)

enum class PolarState { DAY, NIGHT }

data class SunEvents(
    /** Unix ms, or null during polar day or polar night. */
    val sunrise: Double?,
    val sunset: Double?,
    val polar: PolarState?,
)

private fun julianCentury(timeMs: Double) = (timeMs / MS_PER_DAY + UNIX_EPOCH_JD - 2451545) / 36525

private class SolarCoords(val decl: Double, val eqTime: Double, val appLong: Double)

private fun solarCoords(t: Double): SolarCoords {
    val geomMeanLong = (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360
    val geomMeanAnom = 357.52911 + t * (35999.05029 - 0.0001537 * t)
    val eccent = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
    val m = geomMeanAnom * RAD
    val eqCenter =
        sin(m) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
            sin(2 * m) * (0.019993 - 0.000101 * t) +
            sin(3 * m) * 0.000289
    val trueLong = geomMeanLong + eqCenter
    val omega = 125.04 - 1934.136 * t
    val appLong = trueLong - 0.00569 - 0.00478 * sin(omega * RAD)
    val meanObliq = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
    val obliqCorr = meanObliq + 0.00256 * cos(omega * RAD)
    val decl = asin(sin(obliqCorr * RAD) * sin(appLong * RAD)) * DEG
    val tanHalf = tan((obliqCorr * RAD) / 2)
    val y = tanHalf * tanHalf
    val l0 = geomMeanLong * RAD
    val eqTime =
        4 * DEG *
            (y * sin(2 * l0) -
                2 * eccent * sin(m) +
                4 * eccent * y * sin(m) * cos(2 * l0) -
                0.5 * y * y * sin(4 * l0) -
                1.25 * eccent * eccent * sin(2 * m))
    val wrapped = ((appLong % 360) + 360) % 360
    return SolarCoords(decl, eqTime, wrapped)
}

/** NOAA refraction correction in degrees for a geometric elevation in degrees. */
private fun refraction(elevation: Double): Double {
    if (elevation > 85) return 0.0
    val te = tan(elevation * RAD)
    val arcsec = when {
        elevation > 5 -> 58.1 / te - 0.07 / te.pow(3) + 0.000086 / te.pow(5)
        elevation > -0.575 -> 1735 + elevation * (-518.2 + elevation * (103.4 + elevation * (-12.79 + elevation * 0.711)))
        else -> -20.772 / te
    }
    return arcsec / 3600
}

/** Apparent ecliptic longitude of the Sun in degrees [0, 360). Used for the moon phase. */
internal fun sunApparentLongitude(timeMs: Double): Double = solarCoords(julianCentury(timeMs)).appLong

fun sunPosition(lat: Double, lon: Double, timeMs: Double): SunPosition {
    val c = solarCoords(julianCentury(timeMs))
    val minutesUtc = (((timeMs % MS_PER_DAY) + MS_PER_DAY) % MS_PER_DAY) / 60_000
    val trueSolarTime = (((minutesUtc + c.eqTime + 4 * lon) % 1440) + 1440) % 1440
    var hourAngle = trueSolarTime / 4 - 180
    if (hourAngle < -180) hourAngle += 360
    val latR = lat * RAD
    val declR = c.decl * RAD
    val cosZenith = min(1.0, max(-1.0, sin(latR) * sin(declR) + cos(latR) * cos(declR) * cos(hourAngle * RAD)))
    val zenith = acos(cosZenith) * DEG
    val elevation = 90 - zenith
    val altitude = elevation + refraction(elevation)

    val sinZ = sin(zenith * RAD)
    val azimuth = if (sinZ < 1e-9) {
        if (lat >= 0) 180.0 else 0.0
    } else {
        val cosAz = min(1.0, max(-1.0, (sin(latR) * cosZenith - sin(declR)) / (cos(latR) * sinZ)))
        val base = acos(cosAz) * DEG
        if (hourAngle > 0) (base + 180) % 360 else (540 - base) % 360
    }
    return SunPosition(altitude, azimuth)
}

/**
 * Sunrise and sunset (zenith 90.833) of the local mean solar day containing timeMs, i.e. the day
 * whose midnight is lon/15 hours from UTC midnight. Three refinement passes, as in the reference.
 */
fun sunEvents(lat: Double, lon: Double, timeMs: Double): SunEvents {
    val day = floor(timeMs / MS_PER_DAY + lon / 360)
    val noonMs = (day + 0.5 - lon / 360) * MS_PER_DAY
    val latR = lat * RAD
    val cosZenithEvent = cos(90.833 * RAD)
    fun cosHa(decl: Double) = cosZenithEvent / (cos(latR) * cos(decl * RAD)) - tan(latR) * tan(decl * RAD)

    var riseMs = noonMs
    var setMs = noonMs
    repeat(3) {
        val rise = solarCoords(julianCentury(riseMs))
        val set = solarCoords(julianCentury(setMs))
        val cosRise = cosHa(rise.decl)
        val cosSet = cosHa(set.decl)
        if (cosRise > 1 || cosSet > 1) return SunEvents(null, null, PolarState.NIGHT)
        if (cosRise < -1 || cosSet < -1) return SunEvents(null, null, PolarState.DAY)
        val hourAngleDeg = acos(cosRise) * DEG
        val riseMin = 720 - 4 * (lon + hourAngleDeg) - rise.eqTime
        val setHa = acos(cosSet) * DEG
        val setMin = 720 - 4 * (lon - setHa) - set.eqTime
        riseMs = day * MS_PER_DAY + riseMin * 60_000
        setMs = day * MS_PER_DAY + setMin * 60_000
    }
    return SunEvents(floor(riseMs / 1000 + 0.5) * 1000, floor(setMs / 1000 + 0.5) * 1000, null)
}
