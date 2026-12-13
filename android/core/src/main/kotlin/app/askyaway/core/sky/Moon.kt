// Moon position and phase: Meeus, Astronomical Algorithms, chapter 47, truncated series.
// Port of packages/sky-model/src/moon.ts (via Swift). Geocentric (no parallax), no refraction.
package app.askyaway.core.sky

import kotlin.math.abs
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.tan

private const val UNIX_EPOCH_JD = 2440587.5

private fun norm360(x: Double) = ((x % 360) + 360) % 360

/** Ecliptic longitude and latitude in degrees (mean equinox of date); t in Julian centuries. */
private class Ecliptic(val lon: Double, val lat: Double, val t: Double)

private fun ecliptic(timeMs: Double): Ecliptic {
    val jd = timeMs / MS_PER_DAY + UNIX_EPOCH_JD
    val t = (jd - 2451545) / 36525
    val t2 = t * t
    val t3 = t2 * t
    val t4 = t3 * t
    val lp = norm360(218.3164477 + 481267.88123421 * t - 0.0015786 * t2 + t3 / 538841 - t4 / 65194000)
    val d = norm360(297.8501921 + 445267.1114034 * t - 0.0018819 * t2 + t3 / 545868 - t4 / 113065000) * RAD
    val m = norm360(357.5291092 + 35999.0502909 * t - 0.0001536 * t2 + t3 / 24490000) * RAD
    val mp = norm360(134.9633964 + 477198.8675055 * t + 0.0087414 * t2 + t3 / 69699 - t4 / 14712000) * RAD
    val f = norm360(93.272095 + 483202.0175233 * t - 0.0036539 * t2 - t3 / 3526000 + t4 / 863310000) * RAD
    val a1 = norm360(119.75 + 131.849 * t) * RAD
    val a2 = norm360(53.09 + 479264.29 * t) * RAD
    val a3 = norm360(313.45 + 481266.484 * t) * RAD
    val e = 1 - 0.002516 * t - 0.0000074 * t2

    var sl = 0.0
    for (term in moonLongitudeTerms) {
        val arg = term.d * d + term.m * m + term.mp * mp + term.f * f
        sl += term.coef * e.pow(abs(term.m)) * sin(arg)
    }
    var sb = 0.0
    for (term in moonLatitudeTerms) {
        val arg = term.d * d + term.m * m + term.mp * mp + term.f * f
        sb += term.coef * e.pow(abs(term.m)) * sin(arg)
    }
    val lpR = lp * RAD
    sl += 3958 * sin(a1) + 1962 * sin(lpR - f) + 318 * sin(a2)
    sb += -2235 * sin(lpR) +
        382 * sin(a3) +
        175 * sin(a1 - f) +
        175 * sin(a1 + f) +
        127 * sin(lpR - mp) -
        115 * sin(lpR + mp)

    return Ecliptic(norm360(lp + sl / 1e6), sb / 1e6, t)
}

/** Geocentric ecliptic longitude of the Moon in degrees [0, 360). */
fun moonLongitude(timeMs: Double): Double = ecliptic(timeMs).lon

/** moon_phase in [0, 1): ((lambda_moon - lambda_sun) mod 360) / 360. 0 = new, 0.5 = full. */
fun moonPhase(timeMs: Double): Double = norm360(moonLongitude(timeMs) - sunApparentLongitude(timeMs)) / 360

data class MoonPosition(
    /** Degrees above the horizon, geocentric, no refraction. */
    val altitude: Double,
    /** Degrees clockwise from north, [0, 360). */
    val azimuth: Double,
)

fun moonPosition(lat: Double, lon: Double, timeMs: Double): MoonPosition {
    val ecl = ecliptic(timeMs)
    val t = ecl.t
    val eps = (23.439291 - 0.0130042 * t) * RAD
    val lambda = ecl.lon * RAD
    val beta = ecl.lat * RAD
    val ra = atan2(sin(lambda) * cos(eps) - tan(beta) * sin(eps), cos(lambda))
    val dec = asin(sin(beta) * cos(eps) + cos(beta) * sin(eps) * sin(lambda))

    val jd = timeMs / MS_PER_DAY + UNIX_EPOCH_JD
    val gmst = norm360(280.46061837 + 360.98564736629 * (jd - 2451545) + 0.000387933 * t * t - (t * t * t) / 38710000)
    val hourAngle = (gmst + lon) * RAD - ra

    val latR = lat * RAD
    val sinAlt = sin(latR) * sin(dec) + cos(latR) * cos(dec) * cos(hourAngle)
    val altitude = asin(min(1.0, max(-1.0, sinAlt))) * DEG
    val azimuth = norm360(atan2(sin(hourAngle), cos(hourAngle) * sin(latR) - tan(dec) * cos(latR)) * DEG + 180)
    return MoonPosition(altitude, azimuth)
}
