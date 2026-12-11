// Sky model: base gradient by sun altitude, weather modifiers, overlays, sun_x.
// Port of packages/sky-model/src/sky.ts (spec section 8 with the decisions in docs/sky-model.md).
// Pure and deterministic; Double everywhere, same operation order as the reference.
import Foundation

public enum Overlay: String, CaseIterable, Equatable {
    // Declaration order is the order fixed by the sky-fixture.v1 contract.
    case sun, moon, stars
    case clouds_light, clouds_heavy
    case rain, snow, fog
    case wind, storm
}

/// Spec 8.3: gust thresholds in km/h. Storm matches the storm moment (spec 6.3.1).
public let windThresholdKmh: Double = 50
public let stormThresholdKmh: Double = 90

private struct Band {
    let anchor: Double
    let stops: [String]
    let horizon: String
}

private let bands: [Band] = [
    Band(anchor: -18, stops: ["#0A0F24", "#1A2346", "#2B3458"], horizon: "#171D36"), // night
    Band(anchor: -6, stops: ["#1C2550", "#3F3F78", "#86658C"], horizon: "#282D49"), // dusk
    Band(anchor: 0, stops: ["#51668F", "#B08E9A", "#F1C9A4"], horizon: "#414E68"), // civil_twilight
    Band(anchor: 10, stops: ["#4E7DB8", "#E2A87A", "#F6D6A8"], horizon: "#414E68"), // golden
    Band(anchor: 20, stops: ["#1B63B8", "#4E9BE0", "#B9DDF4"], horizon: "#466B69"), // day
]

private struct Palette {
    var stops: [Oklab]
    var horizon: Oklab
}

private func paletteOf(_ b: Band) -> Palette {
    Palette(stops: b.stops.map(hexToOklab), horizon: hexToOklab(b.horizon))
}

/// Decision 3: flat outside -18..20, linear OKLab interpolation between neighbouring anchors.
private func basePalette(_ altitude: Double) -> Palette {
    let first = bands[0]
    let last = bands[bands.count - 1]
    if altitude <= first.anchor { return paletteOf(first) }
    if altitude >= last.anchor { return paletteOf(last) }
    var i = 0
    while altitude > bands[i + 1].anchor { i += 1 }
    let lo = bands[i]
    let hi = bands[i + 1]
    let t = (altitude - lo.anchor) / (hi.anchor - lo.anchor)
    let a = paletteOf(lo)
    let b = paletteOf(hi)
    return Palette(
        stops: (0..<3).map { lerpOklab(a.stops[$0], b.stops[$0], t) },
        horizon: lerpOklab(a.horizon, b.horizon, t)
    )
}

public struct SkyState {
    public var lat: Double
    /// Refraction-corrected sun altitude, degrees (unrounded).
    public var sunAltitude: Double
    /// Degrees clockwise from north.
    public var sunAzimuth: Double
    public var moonAltitude: Double
    /// Degrees clockwise from north.
    public var moonAzimuth: Double
    public var cloudCover: Double
    public var precipMm: Double
    public var snowfallCm: Double
    public var wmoCode: Int
    /// Current gusts from place_file.now; 0 when missing (calm).
    public var windGustKmh: Double

    public init(lat: Double, sunAltitude: Double, sunAzimuth: Double, moonAltitude: Double,
                moonAzimuth: Double, cloudCover: Double, precipMm: Double, snowfallCm: Double, wmoCode: Int,
                windGustKmh: Double = 0) {
        self.lat = lat
        self.sunAltitude = sunAltitude
        self.sunAzimuth = sunAzimuth
        self.moonAltitude = moonAltitude
        self.moonAzimuth = moonAzimuth
        self.cloudCover = cloudCover
        self.precipMm = precipMm
        self.snowfallCm = snowfallCm
        self.wmoCode = wmoCode
        self.windGustKmh = windGustKmh
    }
}

public struct SkyColours: Equatable {
    public var gradient: [String]
    public var horizon: String
    public var overlays: [Overlay]
    /// nil when the sun is not drawn. Unrounded.
    public var sunX: Double?
    /// nil when the moon is not drawn. Unrounded. Same mapping as sunX.
    public var moonX: Double?
}

/// Decision 4: viewer faces the equator; clamp to 0-1. Used for the sun and the moon.
private func azimuthX(lat: Double, azimuth: Double) -> Double {
    let raw = lat >= 0 ? (azimuth - 90) / 180 : ((azimuth - 270 + 360).truncatingRemainder(dividingBy: 360)) / 180
    return min(1, max(0, raw))
}

/// Spec 8.3 modifiers in listed order, applied to a state whose sun/moon values are known.
public func skyFromState(_ s: SkyState) -> SkyColours {
    let base = basePalette(s.sunAltitude)
    var stops = base.stops
    var horizon = base.horizon
    var overlays = Set<Overlay>()

    if s.cloudCover >= 70 {
        stops = stops.map(desaturate)
        horizon = desaturate(horizon)
        overlays.insert(.clouds_heavy)
    }
    if s.cloudCover >= 30 && s.cloudCover < 70 { overlays.insert(.clouds_light) }
    if s.precipMm >= 0.2 && s.snowfallCm == 0 {
        stops = stops.map(darken)
        horizon = darken(horizon)
        overlays.insert(.rain)
    }
    if s.snowfallCm > 0 {
        stops = [stops[0], stops[1], lighten(stops[2])] // the horizon is not lightened
        overlays.insert(.snow)
    }
    if s.wmoCode == 45 || s.wmoCode == 48 { overlays.insert(.fog) }
    // Decision 9: with a thunderstorm (WMO 95-99) any gust from the wind threshold up is only wind,
    // so the thunderstorm sky wins and only its rain slants.
    let thunder = s.wmoCode >= 95 && s.wmoCode <= 99
    let storm = s.windGustKmh >= stormThresholdKmh && !thunder
    if storm {
        // Storm clouds are heavy clouds: they replace light ones. Colours are not changed.
        overlays.remove(.clouds_light)
        overlays.insert(.clouds_heavy)
        overlays.insert(.storm)
    } else if s.windGustKmh >= windThresholdKmh {
        overlays.insert(.wind)
    }
    // Decision 7: heavy cloud (the clouds_heavy threshold) hides the sun and the moon; a storm too
    // (decision 9), and then the stars as well.
    if s.sunAltitude < -6 && s.cloudCover < 40 && !storm { overlays.insert(.stars) }
    let overcast = s.cloudCover >= 70 || storm
    let sunDrawn = s.sunAltitude > 0 && !overcast
    if sunDrawn { overlays.insert(.sun) }
    let moonDrawn = s.sunAltitude <= 0 && s.moonAltitude > 0 && !overcast
    if moonDrawn { overlays.insert(.moon) }

    return SkyColours(
        gradient: stops.map(oklabToHex),
        horizon: oklabToHex(horizon),
        overlays: Overlay.allCases.filter { overlays.contains($0) },
        sunX: sunDrawn ? azimuthX(lat: s.lat, azimuth: s.sunAzimuth) : nil,
        moonX: moonDrawn ? azimuthX(lat: s.lat, azimuth: s.moonAzimuth) : nil
    )
}

public struct SkyInputs {
    public var lat: Double
    public var lon: Double
    public var timeUtc: String
    public var cloudCover: Double
    public var precipMm: Double
    public var snowfallCm: Double
    public var wmoCode: Int
    /// Current gusts in km/h from place_file.now. nil (missing) means calm.
    public var windGustKmh: Double?

    public init(lat: Double, lon: Double, timeUtc: String, cloudCover: Double,
                precipMm: Double, snowfallCm: Double, wmoCode: Int, windGustKmh: Double? = nil) {
        self.lat = lat
        self.lon = lon
        self.timeUtc = timeUtc
        self.cloudCover = cloudCover
        self.precipMm = precipMm
        self.snowfallCm = snowfallCm
        self.wmoCode = wmoCode
        self.windGustKmh = windGustKmh
    }
}

/// Exactly the `expected` object of sky-fixture.v1.
public struct SkyExpected: Equatable {
    public var sunAltitudeDeg: Double
    public var sunAzimuthDeg: Double
    public var moonAltitudeDeg: Double
    public var moonAzimuthDeg: Double
    public var moonPhase: Double
    public var gradient: [String]
    public var horizon: String
    public var overlays: [Overlay]
    public var sunX: Double?
    public var moonX: Double?
    public var sunriseUtc: String?
    public var sunsetUtc: String?
}

public enum SkyError: Error, Equatable {
    case invalidTime(String)
}

private func round4(_ v: Double) -> Double { floor(v * 1e4 + 0.5) / 1e4 }

public func computeSky(_ inputs: SkyInputs) throws -> SkyExpected {
    guard let timeMs = parseISO8601Millis(inputs.timeUtc) else { throw SkyError.invalidTime(inputs.timeUtc) }

    let sun = sunPosition(lat: inputs.lat, lon: inputs.lon, timeMs: timeMs)
    let moon = moonPosition(lat: inputs.lat, lon: inputs.lon, timeMs: timeMs)
    let events = sunEvents(lat: inputs.lat, lon: inputs.lon, timeMs: timeMs)
    let sky = skyFromState(SkyState(
        lat: inputs.lat,
        sunAltitude: sun.altitude,
        sunAzimuth: sun.azimuth,
        moonAltitude: moon.altitude,
        moonAzimuth: moon.azimuth,
        cloudCover: inputs.cloudCover,
        precipMm: inputs.precipMm,
        snowfallCm: inputs.snowfallCm,
        wmoCode: inputs.wmoCode,
        windGustKmh: inputs.windGustKmh ?? 0
    ))

    return SkyExpected(
        sunAltitudeDeg: round4(sun.altitude),
        sunAzimuthDeg: round4(sun.azimuth),
        moonAltitudeDeg: round4(moon.altitude),
        moonAzimuthDeg: round4(moon.azimuth),
        moonPhase: round4(moonPhase(timeMs: timeMs)),
        gradient: sky.gradient,
        horizon: sky.horizon,
        overlays: sky.overlays,
        sunX: sky.sunX.map(round4),
        moonX: sky.moonX.map(round4),
        sunriseUtc: events.sunrise.map(formatISO8601Seconds),
        sunsetUtc: events.sunset.map(formatISO8601Seconds)
    )
}
