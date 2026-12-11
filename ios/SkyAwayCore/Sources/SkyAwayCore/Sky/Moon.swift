// Moon position and phase: Meeus, Astronomical Algorithms, chapter 47, truncated series.
// Port of packages/sky-model/src/moon.ts. Geocentric (no parallax), no refraction.
import Foundation

private let unixEpochJD = 2440587.5

private func norm360(_ x: Double) -> Double {
    (x.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
}

private struct Ecliptic {
    /// Degrees [0, 360), mean equinox of date.
    var lon: Double
    var lat: Double
    /// Julian centuries since J2000 (UT used as the time argument).
    var t: Double
}

private func ecliptic(_ timeMs: Double) -> Ecliptic {
    let jd = timeMs / msPerDay + unixEpochJD
    let t = (jd - 2451545) / 36525
    let t2 = t * t
    let t3 = t2 * t
    let t4 = t3 * t
    let lp = norm360(218.3164477 + 481267.88123421 * t - 0.0015786 * t2 + t3 / 538841 - t4 / 65194000)
    let d = norm360(297.8501921 + 445267.1114034 * t - 0.0018819 * t2 + t3 / 545868 - t4 / 113065000) * rad
    let m = norm360(357.5291092 + 35999.0502909 * t - 0.0001536 * t2 + t3 / 24490000) * rad
    let mp = norm360(134.9633964 + 477198.8675055 * t + 0.0087414 * t2 + t3 / 69699 - t4 / 14712000) * rad
    let f = norm360(93.272095 + 483202.0175233 * t - 0.0036539 * t2 - t3 / 3526000 + t4 / 863310000) * rad
    let a1 = norm360(119.75 + 131.849 * t) * rad
    let a2 = norm360(53.09 + 479264.29 * t) * rad
    let a3 = norm360(313.45 + 481266.484 * t) * rad
    let e = 1 - 0.002516 * t - 0.0000074 * t2

    var sl = 0.0
    for term in moonLongitudeTerms {
        let arg = term.d * d + term.m * m + term.mp * mp + term.f * f
        sl += term.coef * pow(e, abs(term.m)) * sin(arg)
    }
    var sb = 0.0
    for term in moonLatitudeTerms {
        let arg = term.d * d + term.m * m + term.mp * mp + term.f * f
        sb += term.coef * pow(e, abs(term.m)) * sin(arg)
    }
    let lpR = lp * rad
    sl += 3958 * sin(a1) + 1962 * sin(lpR - f) + 318 * sin(a2)
    sb +=
        -2235 * sin(lpR) +
        382 * sin(a3) +
        175 * sin(a1 - f) +
        175 * sin(a1 + f) +
        127 * sin(lpR - mp) -
        115 * sin(lpR + mp)

    return Ecliptic(lon: norm360(lp + sl / 1e6), lat: sb / 1e6, t: t)
}

/// Geocentric ecliptic longitude of the Moon in degrees [0, 360).
public func moonLongitude(timeMs: Double) -> Double {
    ecliptic(timeMs).lon
}

/// moon_phase in [0, 1): ((lambda_moon - lambda_sun) mod 360) / 360. 0 = new, 0.5 = full.
public func moonPhase(timeMs: Double) -> Double {
    norm360(moonLongitude(timeMs: timeMs) - sunApparentLongitude(timeMs: timeMs)) / 360
}

public struct MoonPosition: Equatable {
    /// Degrees above the horizon, geocentric, no refraction.
    public var altitude: Double
    /// Degrees clockwise from north, [0, 360).
    public var azimuth: Double
}

public func moonPosition(lat: Double, lon: Double, timeMs: Double) -> MoonPosition {
    let ecl = ecliptic(timeMs)
    let t = ecl.t
    let eps = (23.439291 - 0.0130042 * t) * rad
    let lambda = ecl.lon * rad
    let beta = ecl.lat * rad
    let ra = atan2(sin(lambda) * cos(eps) - tan(beta) * sin(eps), cos(lambda))
    let dec = asin(sin(beta) * cos(eps) + cos(beta) * sin(eps) * sin(lambda))

    let jd = timeMs / msPerDay + unixEpochJD
    let gmst = norm360(280.46061837 + 360.98564736629 * (jd - 2451545) + 0.000387933 * t * t - (t * t * t) / 38710000)
    let hourAngle = (gmst + lon) * rad - ra

    let latR = lat * rad
    let sinAlt = sin(latR) * sin(dec) + cos(latR) * cos(dec) * cos(hourAngle)
    let altitude = asin(min(1, max(-1, sinAlt))) * deg
    let azimuth = norm360(atan2(sin(hourAngle), cos(hourAngle) * sin(latR) - tan(dec) * cos(latR)) * deg + 180)
    return MoonPosition(altitude: altitude, azimuth: azimuth)
}
