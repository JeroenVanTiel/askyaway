// Sky model: base palette by sun altitude, overlays, weather type and its colours, sun_x.
// Port of packages/sky-model/src/sky.ts (via Swift; spec section 8 with the decisions in
// docs/sky-model.md). Pure and deterministic; Double everywhere, same operation order as the reference.
package app.askyaway.core.sky

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

/** Contract names are the lower-case constant names (`clouds_light`, ...). */
enum class Overlay {
    // Declaration order is the order fixed by the sky-fixture.v1 contract.
    SUN, MOON, STARS,
    CLOUDS_LIGHT, CLOUDS_HEAVY,
    RAIN, SNOW, FOG,
    WIND, STORM;

    val wire: String get() = name.lowercase()
}

/** Spec 8.3: gust thresholds in km/h. Storm matches the storm moment (spec 6.3.1). */
const val WIND_THRESHOLD_KMH = 50.0
const val STORM_THRESHOLD_KMH = 90.0
const val HEAT_THRESHOLD_C = 35.0

/** The four lights of sky art v3 (docs/design/sky-v3). */
enum class SkyLight {
    NIGHT, TWILIGHT, GOLDEN, DAY;

    val wire: String get() = name.lowercase()
}

/** Weather types of sky art v3, decided from the inputs (spec 8.3, decision 10). */
enum class SkyWeather {
    CLEAR, PARTLY, CLOUDY, OVERCAST, FOG, DRIZZLE, RAIN, DOWNPOUR, THUNDER,
    SNOW, BLIZZARD, SLEET, FREEZING, HAIL, WINDY, RAINWIND, STORM, HEAT;

    val wire: String get() = name.lowercase()
}

private class Band(
    val light: SkyLight,
    /** Altitude anchor in degrees. */
    val anchor: Double,
    val stops: List<String>,
    /** Ground colour (the `horizon` output). */
    val ground: String,
    val cloud: String,
    /** The grey rain clouds move towards. */
    val grey: String,
    val fog: String,
    val snowGround: String,
)

// Sky art v3 palettes (decision 10). Colours are flat below -10 and above 20 degrees.
private val bands = listOf(
    Band(SkyLight.NIGHT, -10.0, listOf("#0C1127", "#151D3C", "#222B4E"), "#070A18", "#46507A", "#262D48", "#5A6282", "#7D86A0"),
    Band(SkyLight.TWILIGHT, 0.0, listOf("#5B6A90", "#9D8698", "#BE9B9C"), "#3E4A63", "#ECE4EA", "#7A7D93", "#E9DFE2", "#DBCDCE"),
    Band(SkyLight.GOLDEN, 8.0, listOf("#3F5E9C", "#C48A84", "#F3C493"), "#4B3A44", "#FFF2E6", "#857884", "#E9DFE2", "#EBD9CC"),
    Band(SkyLight.DAY, 20.0, listOf("#2069BC", "#4A96DD", "#8BC1EC"), "#2C6A4C", "#F7FBFE", "#7F8A9C", "#F4F2F2", "#DCE4EC"),
)

/** Colour adjustments per weather type (sky art v3). tone: share from the cloud colour towards the grey. */
private data class Look(
    val tone: Double = 0.0,
    val desat: Double = 0.0,
    val darken: Double = 0.0,
    val fog: Boolean = false,
    val heat: Boolean = false,
    val snowGround: Boolean = false,
)

private const val TONE_WHITE = 0.0
private const val TONE_LIGHT = 0.3
private const val TONE_MEDIUM = 0.55
private const val TONE_DARK = 0.8

private fun look(w: SkyWeather): Look = when (w) {
    SkyWeather.CLEAR -> Look()
    SkyWeather.PARTLY, SkyWeather.WINDY -> Look(tone = TONE_WHITE)
    SkyWeather.CLOUDY -> Look(tone = TONE_WHITE, desat = 0.12)
    SkyWeather.OVERCAST -> Look(tone = TONE_LIGHT, desat = 0.4)
    SkyWeather.FOG -> Look(desat = 0.3, fog = true)
    SkyWeather.DRIZZLE -> Look(tone = TONE_LIGHT, desat = 0.3)
    SkyWeather.RAIN, SkyWeather.RAINWIND -> Look(tone = TONE_MEDIUM, desat = 0.35, darken = 0.08)
    SkyWeather.DOWNPOUR -> Look(tone = TONE_MEDIUM, desat = 0.4, darken = 0.18)
    SkyWeather.THUNDER -> Look(tone = TONE_DARK, desat = 0.4, darken = 0.28)
    SkyWeather.SNOW -> Look(tone = TONE_LIGHT, desat = 0.1, snowGround = true)
    SkyWeather.BLIZZARD -> Look(tone = TONE_MEDIUM, desat = 0.45, snowGround = true)
    SkyWeather.SLEET -> Look(tone = TONE_MEDIUM, desat = 0.4)
    SkyWeather.FREEZING -> Look(tone = TONE_MEDIUM, desat = 0.45)
    SkyWeather.HAIL -> Look(tone = TONE_DARK, desat = 0.35, darken = 0.12)
    SkyWeather.STORM -> Look(tone = TONE_DARK, desat = 0.45, darken = 0.25)
    SkyWeather.HEAT -> Look(heat = true)
}

/** Fog haze: share of the fog colour mixed into the top, middle and bottom stop. */
private val fogHaze = doubleArrayOf(0.38 * 0.6, 0.38, 0.38 * 1.3)
private const val HEAT_HAZE = 0.3

private class Palette(
    val stops: List<Oklab>,
    val ground: Oklab,
    val cloud: Oklab,
    val grey: Oklab,
    val fog: Oklab,
    val snowGround: Oklab,
)

private fun paletteOf(b: Band) = Palette(
    b.stops.map(::hexToOklab), hexToOklab(b.ground), hexToOklab(b.cloud),
    hexToOklab(b.grey), hexToOklab(b.fog), hexToOklab(b.snowGround),
)

/** Decision 3 (anchors changed by decision 10): flat outside the anchors, linear OKLab interpolation between neighbours. */
private fun basePalette(altitude: Double): Palette {
    val first = bands.first()
    val last = bands.last()
    if (altitude <= first.anchor) return paletteOf(first)
    if (altitude >= last.anchor) return paletteOf(last)
    var i = 0
    while (altitude > bands[i + 1].anchor) i += 1
    val lo = bands[i]
    val hi = bands[i + 1]
    val t = (altitude - lo.anchor) / (hi.anchor - lo.anchor)
    val a = paletteOf(lo)
    val b = paletteOf(hi)
    return Palette(
        stops = (0 until 3).map { lerpOklab(a.stops[it], b.stops[it], t) },
        ground = lerpOklab(a.ground, b.ground, t),
        cloud = lerpOklab(a.cloud, b.cloud, t),
        grey = lerpOklab(a.grey, b.grey, t),
        fog = lerpOklab(a.fog, b.fog, t),
        snowGround = lerpOklab(a.snowGround, b.snowGround, t),
    )
}

/** The light whose anchor is nearest; ties go to the lower one. */
fun lightAt(altitude: Double): SkyLight {
    var best = bands[0]
    for (b in bands) if (abs(altitude - b.anchor) < abs(altitude - best.anchor)) best = b
    return best.light
}

private val white = hexToOklab("#FFFFFF")
private val heatGlow = hexToOklab("#FFE2B0")

data class SkyState(
    val lat: Double,
    /** Refraction-corrected sun altitude, degrees (unrounded). */
    val sunAltitude: Double,
    /** Degrees clockwise from north. */
    val sunAzimuth: Double,
    val moonAltitude: Double,
    /** Degrees clockwise from north. */
    val moonAzimuth: Double,
    val cloudCover: Double,
    val precipMm: Double,
    val snowfallCm: Double,
    val wmoCode: Int,
    /** Current gusts from place_file.now; 0 when missing (calm). */
    val windGustKmh: Double = 0.0,
    /** Air temperature; null when unknown (no heat sky). */
    val tempC: Double? = null,
)

data class SkyColours(
    val gradient: List<String>,
    /** Ground colour. */
    val horizon: String,
    val weather: SkyWeather,
    val light: SkyLight,
    /** Cloud colour, with the weather's tone. */
    val cloud: String,
    /** The grey of the light: staircase back pills move towards it. */
    val cloudGrey: String,
    /** Fog and mist band colour. */
    val fog: String,
    val overlays: List<Overlay>,
    /** Null when the sun is not drawn. Unrounded. */
    val sunX: Double?,
    /** Null when the moon is not drawn. Unrounded. Same mapping as sunX. */
    val moonX: Double?,
)

/** Decision 4: viewer faces the equator; clamp to 0-1. Used for the sun and the moon. */
private fun azimuthX(lat: Double, azimuth: Double): Double {
    val raw = if (lat >= 0) (azimuth - 90) / 180 else ((azimuth - 270 + 360) % 360) / 180
    return min(1.0, max(0.0, raw))
}

private fun isRainCode(c: Int) = c in 51..67 || c in 80..82

/** Decision 10: one weather type from the inputs, checked in this order. */
private fun weatherOf(s: SkyState, overlays: Set<Overlay>): SkyWeather {
    val c = s.wmoCode
    if (c in 95..99) return if (c == 96 || c == 99) SkyWeather.HAIL else SkyWeather.THUNDER
    if (Overlay.STORM in overlays) return SkyWeather.STORM
    if (c in listOf(56, 57, 66, 67)) return SkyWeather.FREEZING
    if (Overlay.SNOW in overlays) {
        if (isRainCode(c)) return SkyWeather.SLEET
        return if (c == 75 || c == 86 || Overlay.WIND in overlays) SkyWeather.BLIZZARD else SkyWeather.SNOW
    }
    if (Overlay.RAIN in overlays) {
        if (c == 65 || c == 82 || s.precipMm >= 4) return SkyWeather.DOWNPOUR
        if (Overlay.WIND in overlays) return SkyWeather.RAINWIND
        return if (c in 51..55) SkyWeather.DRIZZLE else SkyWeather.RAIN
    }
    if (Overlay.FOG in overlays) return SkyWeather.FOG
    val t = s.tempC
    if (t != null && t >= HEAT_THRESHOLD_C && s.cloudCover < 70) return SkyWeather.HEAT
    if (Overlay.WIND in overlays) return SkyWeather.WINDY
    if (s.cloudCover >= 90) return SkyWeather.OVERCAST
    if (s.cloudCover >= 70) return SkyWeather.CLOUDY
    if (s.cloudCover >= 30) return SkyWeather.PARTLY
    return SkyWeather.CLEAR
}

/** Spec 8.3: overlays, then the weather type and its colours. */
fun skyFromState(s: SkyState): SkyColours {
    val base = basePalette(s.sunAltitude)
    val light = lightAt(s.sunAltitude)
    val overlays = mutableSetOf<Overlay>()

    if (s.cloudCover >= 70) overlays += Overlay.CLOUDS_HEAVY
    if (s.cloudCover >= 30 && s.cloudCover < 70) overlays += Overlay.CLOUDS_LIGHT
    if (s.precipMm >= 0.2 && s.snowfallCm == 0.0) overlays += Overlay.RAIN
    if (s.snowfallCm > 0) overlays += Overlay.SNOW
    if (s.wmoCode == 45 || s.wmoCode == 48) overlays += Overlay.FOG
    // Decision 9: with a thunderstorm (WMO 95-99) any gust from the wind threshold up is only wind,
    // so the thunderstorm sky wins and only its rain slants.
    val thunder = s.wmoCode in 95..99
    val storm = s.windGustKmh >= STORM_THRESHOLD_KMH && !thunder
    if (storm) {
        // Storm clouds are heavy clouds: they replace light ones.
        overlays -= Overlay.CLOUDS_LIGHT
        overlays += Overlay.CLOUDS_HEAVY
        overlays += Overlay.STORM
    } else if (s.windGustKmh >= WIND_THRESHOLD_KMH) {
        overlays += Overlay.WIND
    }
    // Decision 7: heavy cloud (the clouds_heavy threshold) hides the sun and the moon; a storm too
    // (decision 9), and then the stars as well.
    if (s.sunAltitude < -6 && s.cloudCover < 40 && !storm) overlays += Overlay.STARS
    val overcast = s.cloudCover >= 70 || storm
    val sunDrawn = s.sunAltitude > 0 && !overcast
    if (sunDrawn) overlays += Overlay.SUN
    val moonDrawn = s.sunAltitude <= 0 && s.moonAltitude > 0 && !overcast
    if (moonDrawn) overlays += Overlay.MOON

    val weather = weatherOf(s, overlays)
    val lk = look(weather)
    var stops = base.stops.map { darken(desaturate(it, lk.desat), lk.darken) }.toMutableList()
    if (lk.fog) {
        stops = (0 until 3).map { lerpOklab(stops[it], base.fog, fogHaze[it]) }.toMutableList()
    }
    if (lk.heat) {
        stops[2] = lerpOklab(lerpOklab(stops[2], white, 0.3), heatGlow, if (light == SkyLight.NIGHT) 0.0 else HEAT_HAZE)
        stops[1] = lerpOklab(stops[1], white, 0.12)
    }
    val cloud = desaturate(lerpOklab(base.cloud, base.grey, lk.tone), lk.desat * 0.5)
    val ground = if (lk.snowGround) base.snowGround else desaturate(base.ground, lk.desat * 0.6)

    return SkyColours(
        gradient = stops.map(::oklabToHex),
        horizon = oklabToHex(ground),
        weather = weather,
        light = light,
        cloud = oklabToHex(cloud),
        cloudGrey = oklabToHex(base.grey),
        fog = oklabToHex(base.fog),
        overlays = Overlay.entries.filter { it in overlays },
        sunX = if (sunDrawn) azimuthX(s.lat, s.sunAzimuth) else null,
        moonX = if (moonDrawn) azimuthX(s.lat, s.moonAzimuth) else null,
    )
}

data class SkyInputs(
    val lat: Double,
    val lon: Double,
    val timeUtc: String,
    val cloudCover: Double,
    val precipMm: Double,
    val snowfallCm: Double,
    val wmoCode: Int,
    /** Current gusts in km/h from place_file.now. Null (missing) means calm. */
    val windGustKmh: Double? = null,
    /** Air temperature in °C. Null (missing) means no heat sky. */
    val tempC: Double? = null,
)

/** Exactly the `expected` object of sky-fixture.v1. */
data class SkyExpected(
    val sunAltitudeDeg: Double,
    val sunAzimuthDeg: Double,
    val moonAltitudeDeg: Double,
    val moonAzimuthDeg: Double,
    val moonPhase: Double,
    val gradient: List<String>,
    val horizon: String,
    val overlays: List<Overlay>,
    val weather: SkyWeather,
    val light: SkyLight,
    val cloud: String,
    val cloudGrey: String,
    val fog: String,
    val sunX: Double?,
    val moonX: Double?,
    val sunriseUtc: String?,
    val sunsetUtc: String?,
)

class InvalidTimeException(val time: String) : IllegalArgumentException("invalid time_utc: $time")

private fun round4(v: Double) = floor(v * 1e4 + 0.5) / 1e4

fun computeSky(inputs: SkyInputs): SkyExpected {
    val timeMs = parseISO8601Millis(inputs.timeUtc) ?: throw InvalidTimeException(inputs.timeUtc)

    val sun = sunPosition(inputs.lat, inputs.lon, timeMs)
    val moon = moonPosition(inputs.lat, inputs.lon, timeMs)
    val events = sunEvents(inputs.lat, inputs.lon, timeMs)
    val sky = skyFromState(
        SkyState(
            lat = inputs.lat,
            sunAltitude = sun.altitude,
            sunAzimuth = sun.azimuth,
            moonAltitude = moon.altitude,
            moonAzimuth = moon.azimuth,
            cloudCover = inputs.cloudCover,
            precipMm = inputs.precipMm,
            snowfallCm = inputs.snowfallCm,
            wmoCode = inputs.wmoCode,
            windGustKmh = inputs.windGustKmh ?: 0.0,
            tempC = inputs.tempC,
        ),
    )

    return SkyExpected(
        sunAltitudeDeg = round4(sun.altitude),
        sunAzimuthDeg = round4(sun.azimuth),
        moonAltitudeDeg = round4(moon.altitude),
        moonAzimuthDeg = round4(moon.azimuth),
        moonPhase = round4(moonPhase(timeMs)),
        gradient = sky.gradient,
        horizon = sky.horizon,
        overlays = sky.overlays,
        weather = sky.weather,
        light = sky.light,
        cloud = sky.cloud,
        cloudGrey = sky.cloudGrey,
        fog = sky.fog,
        sunX = sky.sunX?.let(::round4),
        moonX = sky.moonX?.let(::round4),
        sunriseUtc = events.sunrise?.let(::formatISO8601Seconds),
        sunsetUtc = events.sunset?.let(::formatISO8601Seconds),
    )
}
