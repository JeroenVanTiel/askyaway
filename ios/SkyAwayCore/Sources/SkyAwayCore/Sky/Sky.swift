// Sky model: base palette by sun altitude, overlays, weather type and its colours, sun_x.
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

/// The four lights of sky art v3 (docs/design/sky-v3).
public enum SkyLight: String, CaseIterable, Equatable {
    case night, twilight, golden, day
}

/// Weather types of sky art v3, decided from the inputs (spec 8.3, decision 10).
public enum SkyWeather: String, CaseIterable, Equatable {
    case clear, partly, cloudy, overcast, fog, drizzle, rain, downpour, thunder
    case snow, blizzard, sleet, freezing, hail, windy, rainwind, storm, heat
}

private struct Band {
    let light: SkyLight
    /// Altitude anchor in degrees.
    let anchor: Double
    let stops: [String]
    /// Ground colour (the `horizon` output).
    let ground: String
    let cloud: String
    /// The grey rain clouds move towards.
    let grey: String
    let fog: String
    let snowGround: String
}

// Sky art v3 palettes (decision 10). Colours are flat below -10 and above 20 degrees.
private let bands: [Band] = [
    Band(light: .night, anchor: -10, stops: ["#0C1127", "#151D3C", "#222B4E"], ground: "#070A18", cloud: "#46507A", grey: "#262D48", fog: "#5A6282", snowGround: "#7D86A0"),
    Band(light: .twilight, anchor: 0, stops: ["#5B6A90", "#9D8698", "#BE9B9C"], ground: "#3E4A63", cloud: "#ECE4EA", grey: "#7A7D93", fog: "#E9DFE2", snowGround: "#DBCDCE"),
    Band(light: .golden, anchor: 8, stops: ["#3F5E9C", "#C48A84", "#F3C493"], ground: "#4B3A44", cloud: "#FFF2E6", grey: "#857884", fog: "#E9DFE2", snowGround: "#EBD9CC"),
    Band(light: .day, anchor: 20, stops: ["#2069BC", "#4A96DD", "#8BC1EC"], ground: "#2C6A4C", cloud: "#F7FBFE", grey: "#7F8A9C", fog: "#F4F2F2", snowGround: "#DCE4EC"),
]

/// Colour adjustments per weather type (sky art v3). tone: share from the cloud colour towards the grey.
private struct Look {
    var tone: Double = 0
    var desat: Double = 0
    var darken: Double = 0
    var fog = false
    var heat = false
    var snowGround = false
}

private enum Tone {
    static let white = 0.0, light = 0.3, medium = 0.55, dark = 0.8
}

private func look(_ w: SkyWeather) -> Look {
    switch w {
    case .clear: return Look()
    case .partly, .windy: return Look(tone: Tone.white)
    case .cloudy: return Look(tone: Tone.white, desat: 0.12)
    case .overcast: return Look(tone: Tone.light, desat: 0.4)
    case .fog: return Look(desat: 0.3, fog: true)
    case .drizzle: return Look(tone: Tone.light, desat: 0.3)
    case .rain, .rainwind: return Look(tone: Tone.medium, desat: 0.35, darken: 0.08)
    case .downpour: return Look(tone: Tone.medium, desat: 0.4, darken: 0.18)
    case .thunder: return Look(tone: Tone.dark, desat: 0.4, darken: 0.28)
    case .snow: return Look(tone: Tone.light, desat: 0.1, snowGround: true)
    case .blizzard: return Look(tone: Tone.medium, desat: 0.45, snowGround: true)
    case .sleet: return Look(tone: Tone.medium, desat: 0.4)
    case .freezing: return Look(tone: Tone.medium, desat: 0.45)
    case .hail: return Look(tone: Tone.dark, desat: 0.35, darken: 0.12)
    case .storm: return Look(tone: Tone.dark, desat: 0.45, darken: 0.25)
    case .heat: return Look(heat: true)
    }
}

/// Fog haze: share of the fog colour mixed into the top, middle and bottom stop.
private let fogHaze: [Double] = [0.38 * 0.6, 0.38, 0.38 * 1.3]
private let heatHaze = 0.3
public let heatThresholdC: Double = 35

private struct Palette {
    var stops: [Oklab]
    var ground: Oklab
    var cloud: Oklab
    var grey: Oklab
    var fog: Oklab
    var snowGround: Oklab
}

private func paletteOf(_ b: Band) -> Palette {
    Palette(stops: b.stops.map(hexToOklab), ground: hexToOklab(b.ground), cloud: hexToOklab(b.cloud),
            grey: hexToOklab(b.grey), fog: hexToOklab(b.fog), snowGround: hexToOklab(b.snowGround))
}

/// Decision 3 (anchors changed by decision 10): flat outside the anchors, linear OKLab interpolation between neighbours.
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
        ground: lerpOklab(a.ground, b.ground, t),
        cloud: lerpOklab(a.cloud, b.cloud, t),
        grey: lerpOklab(a.grey, b.grey, t),
        fog: lerpOklab(a.fog, b.fog, t),
        snowGround: lerpOklab(a.snowGround, b.snowGround, t)
    )
}

/// The light whose anchor is nearest; ties go to the lower one.
public func lightAt(_ altitude: Double) -> SkyLight {
    var best = bands[0]
    for b in bands where abs(altitude - b.anchor) < abs(altitude - best.anchor) { best = b }
    return best.light
}

private let white = hexToOklab("#FFFFFF")
private let heatGlow = hexToOklab("#FFE2B0")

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
    /// Air temperature; nil when unknown (no heat sky).
    public var tempC: Double?

    public init(lat: Double, sunAltitude: Double, sunAzimuth: Double, moonAltitude: Double,
                moonAzimuth: Double, cloudCover: Double, precipMm: Double, snowfallCm: Double, wmoCode: Int,
                windGustKmh: Double = 0, tempC: Double? = nil) {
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
        self.tempC = tempC
    }
}

public struct SkyColours: Equatable {
    public var gradient: [String]
    /// Ground colour.
    public var horizon: String
    public var weather: SkyWeather
    public var light: SkyLight
    /// Cloud colour, with the weather's tone.
    public var cloud: String
    /// The grey of the light: staircase back pills move towards it.
    public var cloudGrey: String
    /// Fog and mist band colour.
    public var fog: String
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

private func isRainCode(_ c: Int) -> Bool { (51...67).contains(c) || (80...82).contains(c) }

/// Decision 10: one weather type from the inputs, checked in this order.
private func weatherOf(_ s: SkyState, _ overlays: Set<Overlay>) -> SkyWeather {
    let c = s.wmoCode
    if (95...99).contains(c) { return c == 96 || c == 99 ? .hail : .thunder }
    if overlays.contains(.storm) { return .storm }
    if [56, 57, 66, 67].contains(c) { return .freezing }
    if overlays.contains(.snow) {
        if isRainCode(c) { return .sleet }
        return c == 75 || c == 86 || overlays.contains(.wind) ? .blizzard : .snow
    }
    if overlays.contains(.rain) {
        if c == 65 || c == 82 || s.precipMm >= 4 { return .downpour }
        if overlays.contains(.wind) { return .rainwind }
        return (51...55).contains(c) ? .drizzle : .rain
    }
    if overlays.contains(.fog) { return .fog }
    if let t = s.tempC, t >= heatThresholdC, s.cloudCover < 70 { return .heat }
    if overlays.contains(.wind) { return .windy }
    if s.cloudCover >= 90 { return .overcast }
    if s.cloudCover >= 70 { return .cloudy }
    if s.cloudCover >= 30 { return .partly }
    return .clear
}

/// Spec 8.3: overlays, then the weather type and its colours.
public func skyFromState(_ s: SkyState) -> SkyColours {
    let base = basePalette(s.sunAltitude)
    let light = lightAt(s.sunAltitude)
    var overlays = Set<Overlay>()

    if s.cloudCover >= 70 { overlays.insert(.clouds_heavy) }
    if s.cloudCover >= 30 && s.cloudCover < 70 { overlays.insert(.clouds_light) }
    if s.precipMm >= 0.2 && s.snowfallCm == 0 { overlays.insert(.rain) }
    if s.snowfallCm > 0 { overlays.insert(.snow) }
    if s.wmoCode == 45 || s.wmoCode == 48 { overlays.insert(.fog) }
    // Decision 9: with a thunderstorm (WMO 95-99) any gust from the wind threshold up is only wind,
    // so the thunderstorm sky wins and only its rain slants.
    let thunder = s.wmoCode >= 95 && s.wmoCode <= 99
    let storm = s.windGustKmh >= stormThresholdKmh && !thunder
    if storm {
        // Storm clouds are heavy clouds: they replace light ones.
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

    let weather = weatherOf(s, overlays)
    let lk = look(weather)
    var stops = base.stops.map { darken(desaturate($0, lk.desat), lk.darken) }
    if lk.fog {
        stops = (0..<3).map { lerpOklab(stops[$0], base.fog, fogHaze[$0]) }
    }
    if lk.heat {
        stops[2] = lerpOklab(lerpOklab(stops[2], white, 0.3), heatGlow, light == .night ? 0 : heatHaze)
        stops[1] = lerpOklab(stops[1], white, 0.12)
    }
    let cloud = desaturate(lerpOklab(base.cloud, base.grey, lk.tone), lk.desat * 0.5)
    let ground = lk.snowGround ? base.snowGround : desaturate(base.ground, lk.desat * 0.6)

    return SkyColours(
        gradient: stops.map(oklabToHex),
        horizon: oklabToHex(ground),
        weather: weather,
        light: light,
        cloud: oklabToHex(cloud),
        cloudGrey: oklabToHex(base.grey),
        fog: oklabToHex(base.fog),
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
    /// Air temperature in °C. nil (missing) means no heat sky.
    public var tempC: Double?

    public init(lat: Double, lon: Double, timeUtc: String, cloudCover: Double,
                precipMm: Double, snowfallCm: Double, wmoCode: Int, windGustKmh: Double? = nil,
                tempC: Double? = nil) {
        self.lat = lat
        self.lon = lon
        self.timeUtc = timeUtc
        self.cloudCover = cloudCover
        self.precipMm = precipMm
        self.snowfallCm = snowfallCm
        self.wmoCode = wmoCode
        self.windGustKmh = windGustKmh
        self.tempC = tempC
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
    public var weather: SkyWeather
    public var light: SkyLight
    public var cloud: String
    public var cloudGrey: String
    public var fog: String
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
        windGustKmh: inputs.windGustKmh ?? 0,
        tempC: inputs.tempC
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
        weather: sky.weather,
        light: sky.light,
        cloud: sky.cloud,
        cloudGrey: sky.cloudGrey,
        fog: sky.fog,
        sunX: sky.sunX.map(round4),
        moonX: sky.moonX.map(round4),
        sunriseUtc: events.sunrise.map(formatISO8601Seconds),
        sunsetUtc: events.sunset.map(formatISO8601Seconds)
    )
}
