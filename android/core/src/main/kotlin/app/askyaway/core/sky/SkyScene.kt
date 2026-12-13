// Sky art v3 scene, a line-by-line port of SkyScene.swift (itself a port of renderSkySvg in
// web/src/lib/sky-svg.ts). It builds the same SVG element tree with the same random draws, so a sky
// looks the same on the web, iOS and Android; SkySceneTest compares it with fixtures/sky-scenes.
package app.askyaway.core.sky

import java.util.Locale
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** One SVG element: name, attributes in order, children. */
data class SkyElement(
    val name: String,
    val attrs: List<Pair<String, String>> = emptyList(),
    val children: List<SkyElement> = emptyList(),
) {
    operator fun get(key: String): String? = attrs.firstOrNull { it.first == key }?.second

    /** The element as SVG markup, as the web renderer writes it. */
    val svg: String
        get() {
            val a = attrs.joinToString("") { " ${it.first}=\"${escape(it.second)}\"" }
            if (children.isEmpty()) return "<$name$a/>"
            return "<$name$a>" + children.joinToString("") { it.svg } + "</$name>"
        }

    internal fun removing(key: String): SkyElement =
        SkyElement(name, attrs.filter { it.first != key }, children.map { it.removing(key) })

    private companion object {
        fun escape(s: String) = s.replace("&", "&amp;").replace("\"", "&quot;").replace("<", "&lt;").replace(">", "&gt;")
    }
}

/** The part of the sky model output the renderer reads (web `SkyView`). */
data class SkyView(
    val gradient: List<String>,
    val horizon: String,
    val overlays: List<Overlay>,
    val weather: SkyWeather,
    val light: SkyLight,
    val cloud: String,
    val cloudGrey: String,
    val fog: String,
    val sunX: Double?,
    val sunAltitudeDeg: Double,
    val moonX: Double?,
    val moonAltitudeDeg: Double,
    val moonPhase: Double,
) {
    constructor(e: SkyExpected) : this(
        e.gradient, e.horizon, e.overlays, e.weather, e.light, e.cloud, e.cloudGrey, e.fog,
        e.sunX, e.sunAltitudeDeg, e.moonX, e.moonAltitudeDeg, e.moonPhase,
    )
}

/** TALL is the 2:3 panel; WIDE the 5:3 card with text over the sky. */
enum class SkyShape(
    /** Card height in design units (the width is always 280). */
    val height: Double,
) { TALL(420.0), WIDE(168.0) }

/** Text scrim for wide cards: (y fraction, black alpha) (web TEXT_SCRIM), keeps white text at AA. */
val skyTextScrim = listOf(0.0 to 0.24, 0.3 to 0.24, 0.62 to 0.2, 0.8 to 0.55, 1.0 to 0.6)

/** Text scrim for cards with text only along the top (web TEXT_SCRIM_TOP). */
val skyTextScrimTop = listOf(0.0 to 0.24, 0.3 to 0.24, 0.45 to 0.22, 0.65 to 0.0)

/** Where the sky is darkened for white text (web `scrim` option). */
enum class SkyScrim {
    /** No shade. */
    NONE,

    /** Text only in the top 45% (main panel, onboarding preview): the horizon keeps its colour. */
    TOP,

    /** Text from top to bottom (share card, Their day header, widgets). */
    CARD,
}

/** Mulberry32, the same deterministic generator as the web renderer (`rng`). Seeds wrap to 32 bits. */
class SkyRandom(seed: Long) {
    private var state: Int = seed.toInt()

    fun next(): Double {
        state += 0x6d2b79f5
        var t = state
        t = (t xor (t ushr 15)) * (t or 1)
        t = t xor (t + (t xor (t ushr 7)) * (t or 61))
        return (t xor (t ushr 14)).toUInt().toDouble() / 4294967296.0
    }
}

/** sRGB colour helpers with JS rounding (web `mix`, `desat`). */
object SkyHex {
    internal fun rgb(h: String): DoubleArray {
        val v = h.drop(1).toIntOrNull(16) ?: 0
        return doubleArrayOf((v shr 16 and 0xFF).toDouble(), (v shr 8 and 0xFF).toDouble(), (v and 0xFF).toDouble())
    }

    internal fun hex(c: DoubleArray): String =
        "#" + c.joinToString("") { "%02X".format(Locale.ROOT, floor(it + 0.5).coerceIn(0.0, 255.0).toInt()) }

    /** t = 0 gives a, 1 gives b. */
    fun mix(a: String, b: String, t: Double): String {
        val x = rgb(a)
        val y = rgb(b)
        return hex(DoubleArray(3) { x[it] + (y[it] - x[it]) * t })
    }

    fun desat(c: String, t: Double): String {
        val v = rgb(c)
        val l = 0.3 * v[0] + 0.59 * v[1] + 0.11 * v[2]
        return hex(DoubleArray(3) { v[it] + (l - v[it]) * t })
    }
}

/** JS `toFixed` (Locale.ROOT: always a decimal point). */
internal fun fixed(v: Double, digits: Int): String = "%.${digits}f".format(Locale.ROOT, v)

/** The web renderer's `f`: one decimal. */
internal fun f(v: Double): String = fixed(v, 1)

/** JS number to string: integers without a decimal point, others shortest round trip. */
internal fun js(v: Double): String =
    if (v == floor(v) && abs(v) < 1e15) v.toLong().toString() else v.toString()

object SkyScene {
    /** Card width in design units. */
    const val WIDTH = 280.0

    /** The scene for one sky; the root is the `svg` element. */
    fun build(
        sky: SkyView,
        art: SkyArt,
        shape: SkyShape = SkyShape.TALL,
        land: SkyLand = SkyLand.HILLS,
        seed: Long = 1,
        scrim: SkyScrim = SkyScrim.NONE,
        id: String = "sky",
        label: String? = null,
    ): SkyElement = Builder(sky, art, shape.height, land, seed).render(scrim, id, label)

    /** Ground (hills arc) y at design x, in design units from the top of the card. */
    fun groundY(art: SkyArt, shape: SkyShape, x: Double): Double = Geo(shape.height, art.design.size, art).arcY(x)

    /** Sun or moon centre y: on the ground at 0 degrees, rising towards a fifth of the design height by 60. */
    fun bodyCentre(art: SkyArt, shape: SkyShape, x: Double, altitudeDeg: Double): Double =
        Geo(shape.height, art.design.size, art).bodyCentre(x, altitudeDeg)

    /**
     * How far the highest visible sun or moon has climbed into the top text band: 0 while its centre
     * is below half the card height, 1 once it is in the top quarter.
     */
    fun highBodyShade(sky: SkyView, art: SkyArt, shape: SkyShape): Double {
        val w = art.weather[sky.weather.wire] ?: SkyArt.Weather()
        if (w.hideBodies) return 0.0
        val g = Geo(shape.height, art.design.size, art)
        fun centre(x: Double, altitude: Double) = g.bodyCentre(g.w * (0.1 + 0.8 * x), altitude)
        val ys = buildList {
            if (Overlay.SUN in sky.overlays) sky.sunX?.let { add(centre(it, sky.sunAltitudeDeg)) }
            if (Overlay.MOON in sky.overlays) sky.moonX?.let { add(centre(it, sky.moonAltitudeDeg)) }
        }
        val y = ys.minOrNull() ?: return 0.0
        val from = 0.5 * g.h
        val to = 0.26 * g.h
        return ((from - y) / (from - to)).coerceIn(0.0, 1.0)
    }
}

internal class Geo(val h: Double, s: Double, art: SkyArt) {
    val d = min(h, 1.5 * s)
    val w = art.design.w
    private val arc = art.ground.arc

    fun y(share: Double) = h - (1 - share) * d

    fun arcY(x: Double): Double {
        val e = arc[0]
        val m = arc[1]
        val t = x / w
        return y((1 - t) * (1 - t) * e + 2 * t * (1 - t) * m + t * t * e)
    }

    fun bodyCentre(x: Double, altitudeDeg: Double): Double {
        val ground = arcY(x)
        val t = sqrt(altitudeDeg.coerceIn(0.0, 60.0) / 60)
        return ground - t * (ground - y(0.2))
    }
}

private typealias E = SkyElement

private fun e(name: String, vararg attrs: Pair<String, String>, children: List<SkyElement> = emptyList()) =
    SkyElement(name, attrs.toList(), children)

private class CloudShape(val w: Double, val h: Double, val draw: (Double, Double) -> List<SkyElement>)

private class Lane(val lh: Double, val shapes: List<CloudShape>)

private class RingEntry(val li: Int, val i: Int, val s: CloudShape)

private class Builder(
    val sky: SkyView,
    val art: SkyArt,
    height: Double,
    val land: SkyLand,
    seed: Long,
) {
    val g = Geo(height, art.design.size, art)
    val rng = SkyRandom(seed)
    val W = art.design.w
    val S = art.design.size
    val still = art.design.stillS
    val w = art.weather[sky.weather.wire] ?: SkyArt.Weather()

    fun r() = rng.next()

    fun pill(x: Double, y: Double, bw: Double, h: Double, fill: String, op: Double = 1.0): SkyElement {
        val a = mutableListOf("x" to f(x), "y" to f(y), "width" to f(bw), "height" to f(h), "rx" to f(h / 2), "fill" to fill)
        if (op < 1) a += "fill-opacity" to js(op)
        return E("rect", a)
    }

    fun translate(values: String, dur: String, begin: String? = null, glide: Boolean = false): SkyElement {
        val a = mutableListOf<Pair<String, String>>()
        if (glide) a += "data-glide" to "1"
        a += listOf("attributeName" to "transform", "type" to "translate", "values" to values, "dur" to dur)
        if (begin != null) a += "begin" to begin
        a += "repeatCount" to "indefinite"
        return E("animateTransform", a)
    }

    fun cloudShape(kind: String, k: Double, c: String): CloudShape {
        val C = art.clouds
        fun n(key: String) = C[key] ?: 0.0
        val wind = w.wind
        return when (kind) {
            "band" -> {
                val h = S * n("band_h") * k
                val bw = W * n("band_width") * min(k, 1.25)
                CloudShape(bw, h) { x, y -> listOf(pill(x, y, bw, h, c, n("band_opacity"))) }
            }
            "single" -> {
                var h = S * n("single_h") * k
                var bw = h / n("single_ratio")
                if (wind) { bw *= n("wind_stretch"); h *= n("wind_thin") }
                val hh = h
                val ww = bw
                CloudShape(ww, hh) { x, y -> listOf(pill(x, y, ww, hh, c, n("single_opacity"))) }
            }
            "stacked" -> {
                var h = S * n("base_h") * k
                var bw = h / n("base_ratio")
                val tw = bw * n("top_width")
                if (wind) { bw *= n("wind_stretch"); h *= n("wind_thin") }
                val th = h * n("top_height")
                val rise = th * n("top_rise")
                val hh = h
                val ww = bw
                CloudShape(ww, hh + rise) { x, y ->
                    listOf(pill(x + ww * n("top_inset"), y, tw, th, c, n("pill_opacity")), pill(x, y + rise, ww, hh, c, n("pill_opacity")))
                }
            }
            else -> {
                val hb = S * n("stair_h") * k
                val wb = hb / n("stair_ratio")
                val hf = hb * n("front_scale")
                val wf = wb * n("front_scale")
                val fx = wb * n("front_x")
                val fy = hb * n("front_y")
                val back = SkyHex.mix(c, sky.cloudGrey, n("back_shade"))
                CloudShape(max(wb, fx + wf), fy + hf) { x, y -> listOf(pill(x, y, wb, hb, back), pill(x + fx, y + fy, wf, hf, c)) }
            }
        }
    }

    fun precipitation(windy: Boolean): List<SkyElement> {
        val R = art.rain
        val Sn = art.snow
        val Hl = art.hail
        val H = g.h
        val out = mutableListOf<SkyElement>()
        fun more(count: Double) = floor(count * H / S + 0.5).toInt()
        w.rain?.let { rain ->
            val count = rain[0]
            val len = rain[1]
            val secs = rain[2]
            val slant = if (w.storm) R.getValue("storm_slant") else if (w.wind || windy) R.getValue("wind_slant") else R.getValue("slant")
            val reach = W + 60 + (if (w.storm) slant * H else 0.0)
            repeat(more(count)) {
                val x = r() * reach - 10
                val y = r() * H
                val begin = "-" + fixed(r() * secs, 2) + "s"
                out += E(
                    "line",
                    listOf(
                        "x1" to f(x), "y1" to f(y - H), "x2" to f(x - slant * len), "y2" to f(y - H + len),
                        "stroke" to "#FFFFFF", "stroke-width" to js(R.getValue("width")), "stroke-linecap" to "round",
                        "opacity" to js(R.getValue("opacity")),
                    ),
                    listOf(translate("0 0;${f(-slant * H)} ${f(H)}", "${js(secs)}s", begin)),
                )
            }
        }
        w.snow?.let { snow ->
            val count = snow[0]
            val secs = snow[1]
            val blow = if (w.snowWind) Sn.getValue("blow") * H else 0.0
            repeat(more(count)) {
                val x = r() * (W + 40 + blow)
                val y = r() * H
                val sway = 6 + r() * 6
                val radius = fixed((w.flake ?: 0.9) + r() * 1.2, 2)
                val begin = "-" + fixed(r() * secs, 2) + "s"
                out += E(
                    "circle",
                    listOf("cx" to f(x), "cy" to f(y - H), "r" to radius, "fill" to "#FFFFFF", "opacity" to js(Sn.getValue("opacity"))),
                    listOf(translate("0 0;${f(sway - blow / 2)} ${f(H / 2)};${f(-blow)} ${f(H)}", "${js(secs)}s", begin)),
                )
            }
        }
        if (w.hail) {
            repeat(more(Hl.count)) {
                val x = r() * W
                val rr = Hl.size + r() * 1.2
                val secs = 0.7 + r() * 0.3
                val begin = "-" + fixed(r() * secs, 2) + "s"
                val values = if (land == SkyLand.COAST) "0;${f(H)};${f(H)}" else "0;${f(g.y(0.86))};${f(g.y(0.8))};${f(g.y(0.86))}"
                val keyTimes = if (land == SkyLand.COAST) "0;0.81;1" else "0;0.7;0.85;1"
                out += E(
                    "circle",
                    listOf("cx" to f(x), "cy" to "0", "r" to fixed(rr, 2), "fill" to Hl.colour, "stroke" to Hl.edge, "stroke-width" to "0.8"),
                    listOf(
                        e(
                            "animate", "attributeName" to "cy", "values" to values, "keyTimes" to keyTimes,
                            "dur" to fixed(secs, 2) + "s", "begin" to begin, "repeatCount" to "indefinite",
                        ),
                    ),
                )
            }
        }
        return out
    }

    fun ground(gc: String, far: String): List<SkyElement> {
        val night = sky.light == SkyLight.NIGHT
        val layered = sky.light == SkyLight.TWILIGHT || sky.light == SkyLight.GOLDEN
        val H = g.h
        val G = art.ground
        fun Y(s: Double) = g.y(s)
        fun P(pts: List<Pair<Double, Double>>): String =
            pts.mapIndexed { i, p -> "${if (i > 0) "L" else "M"} ${f(W * p.first)} ${f(Y(p.second))}" }.joinToString(" ") +
                " L ${js(W)} ${f(H)} L 0 ${f(H)} Z"
        fun path(d: String, fill: String, extra: List<Pair<String, String>> = emptyList()) =
            E("path", listOf("d" to d, "fill" to fill) + extra)
        return when (land) {
            SkyLand.MOUNTAINS -> {
                val ridge = listOf("stroke-width" to "6", "stroke-linejoin" to "round")
                listOf(
                    path(P(listOf(0.0 to 0.8, 0.18 to 0.56, 0.3 to 0.68, 0.46 to 0.5, 0.64 to 0.72, 0.8 to 0.58, 1.0 to 0.74)), far, listOf("stroke" to far) + ridge),
                    path(P(listOf(0.0 to 0.9, 0.24 to 0.76, 0.42 to 0.85, 0.64 to 0.74, 0.88 to 0.87, 1.0 to 0.84)), gc, listOf("stroke" to gc) + ridge),
                )
            }
            SkyLand.COAST -> {
                val sea = SkyHex.mix(far, if (night) G.sea.night else G.sea.day, G.sea.mix)
                listOf(
                    path("M ${f(W * 0.6)} ${f(Y(0.84))} Q ${f(W * 0.8)} ${f(Y(0.68))} ${js(W)} ${f(Y(0.74))} L ${js(W)} ${f(Y(0.86))} Z", far),
                    e("rect", "y" to f(Y(0.84)), "width" to js(W), "height" to f(H - Y(0.84)), "fill" to sea),
                    pill(W * 0.12, Y(0.88), W * 0.16, 2.0, "#FFFFFF", if (night) 0.25 else 0.45),
                    pill(W * 0.5, Y(0.93), W * 0.22, 2.0, "#FFFFFF", if (night) 0.2 else 0.35),
                    path("M 0 ${f(Y(0.9))} Q ${f(W * 0.2)} ${f(Y(0.84))} ${f(W * 0.36)} ${f(H)} L 0 ${f(H)} Z", gc),
                )
            }
            SkyLand.DUNES -> {
                val sand = SkyHex.mix(gc, if (night) G.sand.night else G.sand.day, G.sand.mix)
                val sandFar = SkyHex.mix(sand, far, G.sand.farMix ?: 0.0)
                listOf(
                    path("M 0 ${f(Y(0.84))} Q ${f(W * 0.3)} ${f(Y(0.7))} ${f(W * 0.62)} ${f(Y(0.84))} Q ${f(W * 0.82)} ${f(Y(0.74))} ${js(W)} ${f(Y(0.8))} L ${js(W)} ${f(H)} L 0 ${f(H)} Z", sandFar),
                    path("M 0 ${f(Y(0.95))} Q ${f(W * 0.45)} ${f(Y(0.76))} ${js(W)} ${f(Y(0.92))} L ${js(W)} ${f(H)} L 0 ${f(H)} Z", sand),
                )
            }
            SkyLand.CITY -> {
                val C = G.city
                val c = SkyHex.desat(SkyHex.mix(gc, if (night) C.night else C.day, C.mix), C.desat)
                val base = Y(C.base)
                val s = mutableListOf(e("rect", "y" to f(base), "width" to js(W), "height" to f(H - base), "fill" to c))
                val lit = mutableListOf<Triple<Double, Double, Double>>()
                for (block in C.blocks) {
                    val X = W * (block.x + (r() - 0.5) * 0.02)
                    val Bw = W * block.w
                    val Bh = g.d * block.h
                    if (Bw >= 12) lit += Triple(X, Bw, Bh)
                    s += e("rect", "x" to f(X), "y" to f(base - Bh), "width" to f(Bw), "height" to f(Bh + 1), "fill" to c)
                    if (block.dome) s += path("M ${f(X - 2)} ${f(base - Bh)} a ${f(Bw / 2 + 2)} ${f(Bw / 2 + 2)} 0 0 1 ${f(Bw + 4)} 0 Z", c)
                }
                if ((night || sky.light == SkyLight.TWILIGHT) && lit.isNotEmpty()) {
                    repeat(C.lights) {
                        val (X, Bw, Bh) = lit[floor(r() * lit.size).toInt()]
                        val x = X + 3 + r() * (Bw - 8)
                        val y = base - 5 - r() * max(0.0, Bh - 8)
                        s += e("rect", "x" to f(x), "y" to f(y), "width" to "2", "height" to "2", "fill" to C.light, "opacity" to "0.8")
                    }
                }
                s
            }
            SkyLand.HILLS -> {
                val ea = G.arc[0]
                val m = G.arc[1]
                buildList {
                    if (layered) {
                        add(path("M 0 ${f(Y(0.86))} Q ${f(W * 0.35)} ${f(Y(0.74))} ${js(W)} ${f(Y(0.82))} L ${js(W)} ${f(H)} L 0 ${f(H)} Z", far, listOf("opacity" to "0.6")))
                    }
                    add(path("M 0 ${f(Y(ea))} Q ${js(W / 2)} ${f(Y(m))} ${js(W)} ${f(Y(ea))} L ${js(W)} ${f(H)} L 0 ${f(H)} Z", gc))
                }
            }
        }
    }

    fun moonPath(cx: Double, cy: Double, r: Double, phase: Double): String {
        val c = cos(2 * Math.PI * phase)
        val rx = r * abs(c)
        val waxing = phase < 0.5
        val outer = if (waxing) 1 else 0
        val inner = if (waxing) (if (c > 0) 0 else 1) else (if (c < 0) 0 else 1)
        return "M${f(cx)} ${f(cy - r)}A${f(r)} ${f(r)} 0 0 $outer ${f(cx)} ${f(cy + r)}A${f(rx)} ${f(r)} 0 0 $inner ${f(cx)} ${f(cy - r)}Z"
    }

    fun render(scrim: SkyScrim, id: String, label: String?): SkyElement {
        val H = g.h
        val D = g.d
        val A = art.lanes
        val B = art.bodies
        val F = art.fog
        fun has(o: Overlay) = o in sky.overlays
        val top = sky.gradient[0]
        val mid = sky.gradient[1]
        val bot = sky.gradient[2]
        val out = mutableListOf<SkyElement>()

        out += e(
            "defs",
            children = listOf(
                e(
                    "linearGradient", "id" to "$id-g", "x1" to "0", "y1" to "0", "x2" to "0", "y2" to "1",
                    children = listOf(
                        e("stop", "data-stop" to "0", "offset" to "0", "stop-color" to top),
                        e("stop", "data-stop" to "1", "offset" to "0.55", "stop-color" to mid),
                        e("stop", "data-stop" to "2", "offset" to "1", "stop-color" to bot),
                    ),
                ),
            ),
        )
        out += e("g", "data-layer" to "sky", children = listOf(e("rect", "width" to js(W), "height" to f(H), "fill" to "url(#$id-g)")))

        val hide = w.hideBodies
        fun bodyX(x: Double) = W * (0.1 + 0.8 * x)
        val moonX = sky.moonX
        val moonOn = has(Overlay.MOON) && moonX != null && !hide
        val mx = if (moonOn) bodyX(moonX) else -999.0
        val my = if (moonOn) g.bodyCentre(mx, sky.moonAltitudeDeg) else -999.0
        if (has(Overlay.STARS) && w.fog == null && !hide) {
            val stars = mutableListOf<SkyElement>()
            var i = 0
            var y = 10.0
            while (y < g.y(B.starTop)) {
                var x = (if (i % 2 == 1) 13.0 else 0.0) + 6
                i += 1
                while (x < W) {
                    // One chance per cell, nudged inside it, with its own size and brightness (web: sky-svg.ts).
                    if (r() <= B.stars / 40) {
                        val sx = x + (r() - 0.5) * 0.9 * B.starCols
                        val sy = y + (r() - 0.5) * 0.9 * B.starRows
                        if (hypot(sx - mx, sy - my) >= S * B.moonR + 10) {
                            val o = fixed(B.starOpacity * (0.6 + r() * 0.4), 2)
                            val radius = fixed(0.6 + r() * 0.9, 1)
                            var tw = emptyList<SkyElement>()
                            if (r() < 0.3) {
                                val dur = fixed(3 + r() * 3, 1) + "s"
                                val begin = "-" + fixed(r() * 5, 1) + "s"
                                tw = listOf(e("animate", "attributeName" to "opacity", "values" to "$o;0.3;$o", "dur" to dur, "begin" to begin, "repeatCount" to "indefinite"))
                            }
                            stars += e("circle", "cx" to fixed(sx, 1), "cy" to fixed(sy, 1), "r" to radius, "opacity" to o, children = tw)
                        }
                    }
                    x += B.starCols
                }
                y += B.starRows
            }
            out += E("g", listOf("data-layer" to "stars", "fill" to "#FFFFFF"), stars)
        }
        if (moonOn) {
            val R = S * B.moonR
            out += e(
                "g", "data-layer" to "moon", "data-phase" to fixed(sky.moonPhase, 4), "data-x" to fixed(moonX, 4),
                "opacity" to js(if (w.fog != null) F.getValue("sun_dim") else 1.0),
                children = listOf(
                    e("circle", "cx" to f(mx), "cy" to f(my), "r" to f(R), "fill" to B.moon, "opacity" to js(B.moonDarkOpacity)),
                    e("path", "data-moon-lit" to "", "d" to moonPath(mx, my, R, sky.moonPhase), "fill" to B.moon),
                ),
            )
        }
        val sx = sky.sunX
        if (has(Overlay.SUN) && sx != null && !hide) {
            val heat = w.heat
            val bx = bodyX(sx)
            val by = g.bodyCentre(bx, sky.sunAltitudeDeg)
            val R = S * B.sunR * (if (heat) B.heatScale else 1.0)
            val sunC = (if (heat) B.sun["heat"] else B.sun[sky.light.wire]) ?: "#FFFFFF"
            val s = mutableListOf<SkyElement>()
            if (heat) {
                s += e("circle", "cx" to f(bx), "cy" to f(by), "r" to f(R * (B.halo + 0.5)), "fill" to "#FFFFFF", "opacity" to fixed(B.haloOpacity * 0.6, 2))
            }
            s += e("circle", "cx" to f(bx), "cy" to f(by), "r" to f(R * B.halo), "fill" to "#FFFFFF", "opacity" to js(B.haloOpacity))
            s += e("circle", "cx" to f(bx), "cy" to f(by), "r" to f(R), "fill" to sunC)
            out += E(
                "g",
                listOf("data-layer" to "sun", "data-x" to fixed(sx, 4), "data-y" to f(by), "opacity" to js(if (w.fog != null) F.getValue("sun_dim") else 1.0)),
                s,
            )
        }

        fun band(y: Double, h: Double, op: Double, x0: Double, dx: Double, dur: Double) =
            e("g", "opacity" to js(op), children = listOf(pill(x0, g.y(y), W + 80 - x0, D * h, sky.fog), translate("0 0;${js(dx)} 0;0 0", "${js(dur)}s")))
        val fog = w.fog ?: 0.0
        if (fog == 1.0) out += e("g", "data-layer" to "fog-back", children = listOf(band(0.72, 0.06, F.getValue("mist_opacity"), -30.0, -10.0, 30.0)))
        if (fog > 1) {
            out += e(
                "g", "data-layer" to "fog-back",
                children = listOf(band(0.5, 0.1, F.getValue("fog_opacity") * 0.7, 40.0, 12.0, 36.0), band(0.68, 0.1, F.getValue("fog_opacity"), -30.0, -10.0, 32.0)),
            )
        }

        val pre = precipitation(has(Overlay.WIND))
        if (pre.isNotEmpty()) out += E("g", listOf("data-layer" to "precipitation"), pre)

        // Clouds: one loop for all of them (see sky-svg.ts).
        val cloudsOut = mutableListOf<SkyElement>()
        val frontOut = mutableListOf<SkyElement>()
        val inFront = land == SkyLand.MOUNTAINS || land == SkyLand.CITY
        var boltOut: SkyElement? = null
        val size = w.size ?: 1.0
        fun lane(kinds: List<String>?, y0: Double, y1: Double, scale: Double): Lane {
            val lh = D * (y1 - y0)
            return Lane(
                lh,
                kinds.orEmpty().map { kind ->
                    var s = cloudShape(kind, size * scale, sky.cloud)
                    if (s.h > lh) s = cloudShape(kind, size * scale * lh / s.h, sky.cloud)
                    s
                },
            )
        }
        val lanes = listOf(
            lane(w.up, A.getValue("top"), A.getValue("split"), A.getValue("up_scale")),
            lane(w.low, A.getValue("split"), A.getValue("bottom"), 1.0),
        )
        val ring = mutableListOf<RingEntry>()
        for (i in 0 until max(lanes[0].shapes.size, lanes[1].shapes.size)) {
            lanes.forEachIndexed { li, ln -> if (i < ln.shapes.size) ring += RingEntry(li, i, ln.shapes[i]) }
        }
        val m = A.getValue("margin")
        val ringW = if (ring.isEmpty()) 0.0 else W + ring.maxOf { it.s.w } + 2 * m
        val step = ringW / max(1, ring.size)
        val edge = A.getValue("edge")
        val spare = W - 2 * edge - ring.sumOf { it.s.w }
        val xs: List<Double>
        if (ring.size > 1 && spare > 0) {
            val gp = spare / ring.size
            var at = edge + r() * gp
            xs = ring.map { entry -> val v = at; at += entry.s.w + gp; v }
        } else {
            val x0 = W * 0.05 + r() * max(0.0, min(W * 0.5, W * 0.95 - step - W * 0.05))
            xs = ring.indices.map { k -> val v = x0 + k * step; if (v >= W) v - ringW else v }
        }
        var room = Double.POSITIVE_INFINITY
        ring.forEachIndexed { k, entry ->
            val nx = (k + 1) % ring.size
            if (entry.li != ring[nx].li) {
                val d = ((xs[nx] - xs[k]).rem(ringW) + ringW).rem(ringW) - entry.s.w
                room = min(room, d)
            }
        }
        val swing = if (room == Double.POSITIVE_INFINITY) 0.0 else A.getValue("swing") * max(0.0, room - 4) / 2
        val gap = if (room < 4) max(A.getValue("gap"), 0.01) else A.getValue("gap")
        val speed = (if (w.wind) A.getValue("wind_speed") else A.getValue("speed")) * (w.speed ?: 1.0)
        val dur = ringW / max(0.05, speed)
        val contrast = A.getValue("contrast")
        val swingSecs = if (swing > 0.5 && contrast > 0) 2 * Math.PI * swing / ((contrast / 2) * speed) else 0.0
        fun sway(li: Int): List<SkyElement> {
            if (swingSecs == 0.0) return emptyList()
            val v = (0 until 25).joinToString(";") { k -> "${f((if (li == 1) -1.0 else 1.0) * swing * sin(2 * Math.PI * k / 24))} 0" }
            return listOf(translate(v, f(swingSecs) + "s", f(still - swingSecs) + "s"))
        }
        ring.forEachIndexed { k, entry ->
            val li = entry.li
            val s = entry.s
            val lh = lanes[li].lh
            val xi = xs[k]
            val free = max(0.0, lh - s.h - D * gap / 2)
            val away = r() * A.getValue("drift") * free
            val y = if (li == 1) g.y(A.getValue("split")) + D * gap / 2 + away else g.y(A.getValue("split")) - D * gap / 2 - s.h - away
            val glide = translate("0 0;${f(-ringW)} 0", f(dur) + "s", f(still - dur) + "s", glide = true)
            fun looped(draw: List<SkyElement>) = e(
                "g",
                children = listOf(e("g", children = draw + e("g", "transform" to "translate(${f(ringW)} 0)", children = draw) + glide)) + sway(li),
            )
            val cloud = looped(s.draw(xi, y))
            if (li == 1 && inFront) frontOut += cloud else cloudsOut += cloud
            if (w.flash && li == 1 && entry.i == 0) {
                val T = art.thunder
                val one = e(
                    "g", "transform" to "translate(${f(xi + s.w * 0.45)} ${f(y + s.h * 0.75)}) scale(${js(T.boltScale)})",
                    children = listOf(e("path", "d" to T.path, "fill" to T.bolt, "stroke" to T.bolt, "stroke-width" to "2", "stroke-linejoin" to "round")),
                )
                boltOut = e(
                    "g", "data-layer" to "bolt", "opacity" to "0",
                    children = listOf(
                        e(
                            "animate", "attributeName" to "opacity", "values" to "0;0;1;0.3;1;0;0", "keyTimes" to "0;0.4;0.42;0.45;0.47;0.55;1",
                            "dur" to "6s", "repeatCount" to "indefinite",
                        ),
                        looped(listOf(one)),
                    ),
                )
            }
        }
        if (cloudsOut.isNotEmpty()) out += E("g", listOf("data-layer" to "clouds"), cloudsOut)
        if (w.flash) {
            val fl = art.thunder.flash
            out += e(
                "g", "data-layer" to "flash",
                children = listOf(
                    e(
                        "rect", "width" to js(W), "height" to f(H), "fill" to art.thunder.flashColour, "opacity" to "0",
                        children = listOf(
                            e(
                                "animate", "attributeName" to "opacity",
                                "values" to "0;0;${js(fl)};${fixed(fl / 4, 2)};${fixed(fl * 0.75, 2)};0;0",
                                "keyTimes" to "0;0.4;0.42;0.45;0.47;0.55;1", "dur" to "6s", "repeatCount" to "indefinite",
                            ),
                        ),
                    ),
                ),
            )
        }

        val far = SkyHex.mix(sky.horizon, bot, art.ground.farMix)
        out += E("g", listOf("data-layer" to "ground", "data-horizon" to "", "fill" to sky.horizon), ground(sky.horizon, far))
        if (frontOut.isNotEmpty()) out += E("g", listOf("data-layer" to "clouds-front"), frontOut).removing("fill-opacity")
        if (fog == 1.0) out += e("g", "data-layer" to "fog-front", children = listOf(band(0.86, 0.08, F.getValue("mist_opacity") * 1.2, W * 0.17, 8.0, 34.0)))
        if (fog > 1) out += e("g", "data-layer" to "fog-front", children = listOf(band(0.8, 0.14, F.getValue("fog_opacity"), W * 0.1, 8.0, 34.0)))

        val detail = mutableListOf<SkyElement>()
        val ea = art.ground.arc[0]
        val mArc = art.ground.arc[1]
        if (w.glaze && land == SkyLand.HILLS) {
            detail += e(
                "path", "d" to "M 0 ${f(g.y(ea))} Q ${js(W / 2)} ${f(g.y(mArc))} ${js(W)} ${f(g.y(ea))}", "stroke" to art.glaze,
                "stroke-width" to "2", "fill" to "none", "opacity" to "0.85",
            )
        }
        if (w.hail && land == SkyLand.HILLS) {
            val n = art.hail.resting
            for (i in 0 until n) {
                val x = W * (0.06 + i.toDouble() / n + (r() - 0.5) * 0.04)
                detail += e(
                    "circle", "cx" to f(x), "cy" to f(g.arcY(x) + 2.5), "r" to fixed(art.hail.size * 0.8, 2),
                    "fill" to art.hail.colour, "stroke" to art.hail.edge, "stroke-width" to "0.8",
                )
            }
        }
        if (w.heat) {
            for (i in 0 until 3) {
                val y = g.y(art.heat.getValue("y") + i * 0.035)
                detail += e(
                    "path", "d" to "M 10 ${f(y)} q 15 -3 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0 t 30 0",
                    "stroke" to "#FFFFFF", "stroke-width" to "1.3", "stroke-linecap" to "round", "fill" to "none",
                    "opacity" to fixed(max(0.0, art.heat.getValue("shimmer") - i * 0.13), 2),
                    children = listOf(translate("0 0;-15 0;0 0", "4s")),
                )
            }
        }
        if (detail.isNotEmpty()) out += E("g", listOf("data-layer" to "ground-detail"), detail)
        boltOut?.let { out += it }

        if (scrim != SkyScrim.NONE) {
            val stops = (if (scrim == SkyScrim.TOP) skyTextScrimTop else skyTextScrim).map { (y, a) ->
                e("stop", "offset" to js(y), "stop-color" to "#000000", "stop-opacity" to js(a))
            }
            out += e("defs", children = listOf(E("linearGradient", listOf("id" to "$id-scrim", "x1" to "0", "y1" to "0", "x2" to "0", "y2" to "1"), stops)))
            out += e("g", "data-layer" to "scrim", children = listOf(e("rect", "width" to js(W), "height" to f(H), "fill" to "url(#$id-scrim)")))
        }

        val a11y = if (label != null) listOf("role" to "img", "aria-label" to label) else listOf("aria-hidden" to "true")
        return E(
            "svg",
            listOf(
                "data-sky" to "", "data-weather" to sky.weather.wire, "data-light" to sky.light.wire, "data-land" to land.name.lowercase(),
                "xmlns" to "http://www.w3.org/2000/svg", "viewBox" to "0 0 ${js(W)} ${f(H)}", "preserveAspectRatio" to "xMidYMax slice",
            ) + a11y + listOf("style" to "display:block;inline-size:100%;block-size:100%"),
            out,
        )
    }
}
