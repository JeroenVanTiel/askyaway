// NOAA solar position in IEEE double precision. Port of packages/sky-model/src/sun.ts.
// Altitude includes the NOAA refraction correction. Sunrise/sunset use zenith 90.833 degrees.
// JS `%` is truncating, so `truncatingRemainder` is used wherever the reference uses `%`.
import Foundation

let rad = Double.pi / 180
let deg = 180 / Double.pi
let msPerDay = 86_400_000.0
private let unixEpochJD = 2440587.5

public struct SunPosition: Equatable {
    /// Degrees above the horizon, refraction-corrected.
    public var altitude: Double
    /// Degrees clockwise from north, [0, 360).
    public var azimuth: Double
}

public enum PolarState: String, Equatable {
    case day, night
}

public struct SunEvents: Equatable {
    /// Unix ms, or nil during polar day or polar night.
    public var sunrise: Double?
    public var sunset: Double?
    public var polar: PolarState?
}

private func julianCentury(_ timeMs: Double) -> Double {
    (timeMs / msPerDay + unixEpochJD - 2451545) / 36525
}

private struct SolarCoords {
    var decl: Double
    var eqTime: Double
    var appLong: Double
}

private func solarCoords(_ t: Double) -> SolarCoords {
    let geomMeanLong = (280.46646 + t * (36000.76983 + t * 0.0003032)).truncatingRemainder(dividingBy: 360)
    let geomMeanAnom = 357.52911 + t * (35999.05029 - 0.0001537 * t)
    let eccent = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
    let m = geomMeanAnom * rad
    let eqCenter =
        sin(m) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
        sin(2 * m) * (0.019993 - 0.000101 * t) +
        sin(3 * m) * 0.000289
    let trueLong = geomMeanLong + eqCenter
    let omega = 125.04 - 1934.136 * t
    let appLong = trueLong - 0.00569 - 0.00478 * sin(omega * rad)
    let meanObliq = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
    let obliqCorr = meanObliq + 0.00256 * cos(omega * rad)
    let decl = asin(sin(obliqCorr * rad) * sin(appLong * rad)) * deg
    let tanHalf = tan((obliqCorr * rad) / 2)
    let y = tanHalf * tanHalf
    let l0 = geomMeanLong * rad
    let eqTime =
        4 * deg *
        (y * sin(2 * l0) -
            2 * eccent * sin(m) +
            4 * eccent * y * sin(m) * cos(2 * l0) -
            0.5 * y * y * sin(4 * l0) -
            1.25 * eccent * eccent * sin(2 * m))
    let wrapped = ((appLong.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
    return SolarCoords(decl: decl, eqTime: eqTime, appLong: wrapped)
}

/// NOAA refraction correction in degrees for a geometric elevation in degrees.
private func refraction(_ elevation: Double) -> Double {
    if elevation > 85 { return 0 }
    let te = tan(elevation * rad)
    let arcsec: Double
    if elevation > 5 {
        arcsec = 58.1 / te - 0.07 / pow(te, 3) + 0.000086 / pow(te, 5)
    } else if elevation > -0.575 {
        arcsec = 1735 + elevation * (-518.2 + elevation * (103.4 + elevation * (-12.79 + elevation * 0.711)))
    } else {
        arcsec = -20.772 / te
    }
    return arcsec / 3600
}

/// Apparent ecliptic longitude of the Sun in degrees [0, 360). Used for the moon phase.
func sunApparentLongitude(timeMs: Double) -> Double {
    solarCoords(julianCentury(timeMs)).appLong
}

public func sunPosition(lat: Double, lon: Double, timeMs: Double) -> SunPosition {
    let c = solarCoords(julianCentury(timeMs))
    let minutesUtc = ((timeMs.truncatingRemainder(dividingBy: msPerDay) + msPerDay).truncatingRemainder(dividingBy: msPerDay)) / 60_000
    let trueSolarTime = ((((minutesUtc + c.eqTime + 4 * lon).truncatingRemainder(dividingBy: 1440)) + 1440)
        .truncatingRemainder(dividingBy: 1440))
    var hourAngle = trueSolarTime / 4 - 180
    if hourAngle < -180 { hourAngle += 360 }
    let latR = lat * rad
    let declR = c.decl * rad
    let cosZenith = min(1, max(-1, sin(latR) * sin(declR) + cos(latR) * cos(declR) * cos(hourAngle * rad)))
    let zenith = acos(cosZenith) * deg
    let elevation = 90 - zenith
    let altitude = elevation + refraction(elevation)

    let sinZ = sin(zenith * rad)
    var azimuth: Double
    if sinZ < 1e-9 {
        azimuth = lat >= 0 ? 180 : 0
    } else {
        let cosAz = min(1, max(-1, (sin(latR) * cosZenith - sin(declR)) / (cos(latR) * sinZ)))
        let base = acos(cosAz) * deg
        azimuth = hourAngle > 0 ? (base + 180).truncatingRemainder(dividingBy: 360) : (540 - base).truncatingRemainder(dividingBy: 360)
    }
    return SunPosition(altitude: altitude, azimuth: azimuth)
}

/// Sunrise and sunset (zenith 90.833) of the local mean solar day containing timeMs, i.e. the day
/// whose midnight is lon/15 hours from UTC midnight. Three refinement passes, as in the reference.
public func sunEvents(lat: Double, lon: Double, timeMs: Double) -> SunEvents {
    let day = floor(timeMs / msPerDay + lon / 360)
    let noonMs = (day + 0.5 - lon / 360) * msPerDay
    let latR = lat * rad
    let cosZenithEvent = cos(90.833 * rad)

    var riseMs = noonMs
    var setMs = noonMs
    for _ in 0..<3 {
        let rise = solarCoords(julianCentury(riseMs))
        let set = solarCoords(julianCentury(setMs))
        func cosHa(_ decl: Double) -> Double {
            cosZenithEvent / (cos(latR) * cos(decl * rad)) - tan(latR) * tan(decl * rad)
        }
        let cosRise = cosHa(rise.decl)
        let cosSet = cosHa(set.decl)
        if cosRise > 1 || cosSet > 1 { return SunEvents(sunrise: nil, sunset: nil, polar: .night) }
        if cosRise < -1 || cosSet < -1 { return SunEvents(sunrise: nil, sunset: nil, polar: .day) }
        let hourAngleDeg = acos(cosRise) * deg
        let riseMin = 720 - 4 * (lon + hourAngleDeg) - rise.eqTime
        let setHa = acos(cosSet) * deg
        let setMin = 720 - 4 * (lon - setHa) - set.eqTime
        riseMs = day * msPerDay + riseMin * 60_000
        setMs = day * msPerDay + setMin * 60_000
    }
    return SunEvents(sunrise: floor(riseMs / 1000 + 0.5) * 1000, sunset: floor(setMs / 1000 + 0.5) * 1000, polar: nil)
}
