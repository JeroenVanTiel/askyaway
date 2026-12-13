package app.askyaway.core.sky

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.File
import java.util.Locale
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The Kotlin sky scene matches the web renderer's SVG (fixtures/sky-scenes, tools/gen-sky-scenes.ts):
 * same elements in the same order, same attributes, numbers within a rounding step. Port of SkySceneTests.swift.
 */
class SkySceneTest {
    private class Scene(val name: String, val view: SkyView, val shape: SkyShape, val land: SkyLand, val seed: Long, val scrim: SkyScrim, val svg: String)

    private companion object {
        val repoRoot = File(System.getProperty("askyaway.repoRoot"))
        val art: SkyArt = SkyArt.parse(File(repoRoot, "assets/sky/sky.v3.json").readText())

        val scenes: List<Scene> by lazy {
            val text = File(repoRoot, "fixtures/sky-scenes/scenes.v1.json").readText()
            Json.parseToJsonElement(text).jsonObject.getValue("scenes").jsonArray.map { el ->
                val o = el.jsonObject
                val v = o.getValue("view").jsonObject
                val opt = o.getValue("options").jsonObject
                fun JsonObject.d(k: String) = getValue(k).jsonPrimitive.double
                fun JsonObject.s(k: String) = getValue(k).jsonPrimitive.content
                val scrim = opt.getValue("scrim").jsonPrimitive.let { p ->
                    when (p.booleanOrNull) {
                        true -> SkyScrim.CARD
                        false -> SkyScrim.NONE
                        null -> if (p.content == "top") SkyScrim.TOP else SkyScrim.NONE
                    }
                }
                Scene(
                    name = o.s("name"),
                    view = SkyView(
                        gradient = v.getValue("gradient").jsonArray.map { it.jsonPrimitive.content },
                        horizon = v.s("horizon"),
                        overlays = v.getValue("overlays").jsonArray.map { Overlay.valueOf(it.jsonPrimitive.content.uppercase()) },
                        weather = SkyWeather.valueOf(v.s("weather").uppercase()),
                        light = SkyLight.valueOf(v.s("light").uppercase()),
                        cloud = v.s("cloud"), cloudGrey = v.s("cloud_grey"), fog = v.s("fog"),
                        sunX = v["sun_x"]?.jsonPrimitive?.doubleOrNull, sunAltitudeDeg = v.d("sun_altitude_deg"),
                        moonX = v["moon_x"]?.jsonPrimitive?.doubleOrNull, moonAltitudeDeg = v.d("moon_altitude_deg"),
                        moonPhase = v.d("moon_phase"),
                    ),
                    shape = if (opt.s("shape") == "wide") SkyShape.WIDE else SkyShape.TALL,
                    land = SkyLand.valueOf(opt.s("land").uppercase()),
                    seed = opt.getValue("seed").jsonPrimitive.int.toLong(),
                    scrim = scrim,
                    svg = o.s("svg"),
                )
            }
        }

        fun build(s: Scene, seed: Long = s.seed) = SkyScene.build(s.view, art, s.shape, s.land, seed, s.scrim)

        /** Same text, numbers within a rounding step of one decimal (JS and Java round ties differently). */
        fun same(a: String, b: String): Boolean {
            if (a == b) return true
            val (ta, na) = split(a)
            val (tb, nb) = split(b)
            return ta == tb && na.size == nb.size && na.zip(nb).all { (x, y) -> abs(x - y) <= 0.11 }
        }

        fun split(s: String): Pair<String, List<Double>> {
            val text = StringBuilder()
            val nums = mutableListOf<Double>()
            var cur = StringBuilder()
            fun flush() { if (cur.isNotEmpty()) { nums += cur.toString().toDoubleOrNull() ?: Double.NaN; text.append('#'); cur = StringBuilder() } }
            for (ch in s) {
                if (ch.isDigit() || ch == '.' || (ch == '-' && cur.isEmpty())) cur.append(ch) else { flush(); text.append(ch) }
            }
            flush()
            return text.toString() to nums
        }

        fun compare(a: SkyElement, b: SkyElement, path: String, problems: MutableList<String>) {
            val here = "$path/${a.name}"
            if (a.name != b.name) { problems += "$here: element ${a.name} vs ${b.name}"; return }
            val ak = a.attrs.map { it.first }.toSet()
            val bk = b.attrs.map { it.first }.toSet()
            if (ak != bk) problems += "$here: attributes ${ak.sorted()} vs ${bk.sorted()}"
            for ((k, v) in a.attrs) { val w = b[k]; if (w != null && !same(v, w)) problems += "$here@$k: $v vs $w" }
            if (a.children.size != b.children.size) { problems += "$here: ${a.children.size} children vs ${b.children.size}"; return }
            a.children.zip(b.children).forEachIndexed { i, (x, y) -> compare(x, y, "$here[$i]", problems) }
        }
    }

    @Test
    fun scenesMatchTheWebRenderer() {
        assertTrue(scenes.size >= 40)
        assertTrue(scenes.any { it.scrim == SkyScrim.TOP })
        for (s in scenes) {
            val web = assertNotNull(MiniSvg.parse(s.svg), s.name)
            val problems = mutableListOf<String>()
            compare(build(s), web, s.name, problems)
            assertTrue(problems.isEmpty(), problems.take(5).joinToString("\n"))
        }
    }

    @Test
    fun comparisonNoticesADifferentSeed() {
        val s = scenes.first { it.name == "thunder_city_night" }
        val problems = mutableListOf<String>()
        compare(build(s, s.seed + 1), assertNotNull(MiniSvg.parse(s.svg)), s.name, problems)
        assertFalse(problems.isEmpty())
    }

    @Test
    fun everyWeatherAndLandAppears() {
        assertEquals(SkyWeather.entries.toSet(), scenes.map { it.view.weather }.toSet())
        assertEquals(SkyLand.entries.toSet(), scenes.map { it.land }.toSet())
    }

    @Test
    fun numbersAreWrittenWithADecimalPointInAnyLocale() {
        val before = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("nl-NL"))
            val s = scenes.first()
            val problems = mutableListOf<String>()
            compare(build(s), assertNotNull(MiniSvg.parse(s.svg)), s.name, problems)
            assertTrue(problems.isEmpty(), problems.take(3).joinToString("\n"))
        } finally {
            Locale.setDefault(before)
        }
    }

    @Test
    fun drawingReadsTheScene() {
        val s = scenes.first { it.name == "thunder_city_night" }
        val drawing = SkyDrawing(build(s))
        assertEquals(280.0, drawing.width)
        assertEquals(168.0, drawing.height)
        val layers = drawing.root.children
        assertTrue(layers.isNotEmpty())
        // The sky rect is painted with the three-stop gradient.
        val fill = assertIs<SkyPaint.Gradient>(layers[0].children[0].fill)
        assertEquals(s.view.gradient, fill.stops.map { it.hex })
    }

    @Test
    fun animationKeyframes() {
        val a = SkyAnimation(SkyAnimation.Target.OPACITY, listOf(listOf(0.0), listOf(0.0), listOf(1.0), listOf(0.0)), listOf(0.0, 0.4, 0.5, 1.0), 10.0, 0.0)
        assertEquals(0.0, a.valueAt(3.0)!![0])
        assertEquals(0.5, a.valueAt(4.5)!![0], 1e-9)
        assertEquals(1.0, a.valueAt(5.0)!![0], 1e-9)
        assertEquals(0.5, a.valueAt(7.5)!![0], 1e-9)
        assertEquals(0.5, a.valueAt(14.5)!![0], 1e-9) // repeats
        val late = SkyAnimation(SkyAnimation.Target.TRANSLATE, listOf(listOf(0.0, 0.0), listOf(-100.0, 0.0)), listOf(0.0, 1.0), 100.0, 2.6 - 100)
        assertEquals(0.0, late.valueAt(2.6)!![0], 1e-9) // the still frame is the laid-out position
        assertEquals(-50.0, late.valueAt(52.6)!![0], 1e-9)
        val delayed = SkyAnimation(SkyAnimation.Target.TRANSLATE, listOf(listOf(0.0, 0.0), listOf(5.0, 0.0)), listOf(0.0, 1.0), 1.0, 3.0)
        assertNull(delayed.valueAt(2.0))
    }

    @Test
    fun pathData() {
        assertEquals(listOf(SkyPathOp.Move(10.0, 0.0), SkyPathOp.Line(20.0, -5.0), SkyPathOp.Close), SkyPathData.parse("M 10 0 L 20 -5 Z"))
        assertEquals(
            listOf(SkyPathOp.Move(10.0, 5.0), SkyPathOp.Quad(25.0, 2.0, 40.0, 5.0), SkyPathOp.Quad(55.0, 8.0, 70.0, 5.0)),
            SkyPathData.parse("M 10 5 q 15 -3 30 0 t 30 0"),
        )
        // Half circle from top to bottom through the right, then back on a straight terminator (rx 0).
        val half = SkyPathData.parse("M10.0 0.0A10.0 10.0 0 0 1 10.0 20.0A0.0 10.0 0 0 0 10.0 0.0Z")
        val first = assertIs<SkyPathOp.Cubic>(half[1])
        assertEquals(20.0, first.x, 1e-9)
        assertEquals(10.0, first.y, 1e-9)
        assertEquals(SkyPathOp.Line(10.0, 0.0), half[half.size - 2])
        // Relative arc (the city dome): ends 24 to the right.
        val dome = SkyPathData.parse("M 0 50 a 12.0 12.0 0 0 1 24.0 0 Z")
        val end = assertIs<SkyPathOp.Cubic>(dome[dome.size - 2])
        assertEquals(24.0, end.x, 1e-9)
        assertEquals(50.0, end.y, 1e-9)
    }

    @Test
    fun highBodyShade() {
        fun view(weather: SkyWeather = SkyWeather.CLEAR, overlays: List<Overlay>, sun: Double = 0.0, moon: Double = 0.0) = SkyView(
            listOf("#2069BC", "#4A96DD", "#8BC1EC"), "#2C6A4C", overlays, weather, SkyLight.DAY, "#FFFFFF", "#CCCCCC", "#DDDDDD",
            0.8, sun, 0.3, moon, 0.5,
        )
        fun shade(v: SkyView) = SkyScene.highBodyShade(v, art, SkyShape.WIDE)
        assertEquals(0.0, shade(view(overlays = emptyList(), sun = 60.0)), "no sun or moon drawn")
        assertEquals(0.0, shade(view(overlays = listOf(Overlay.SUN), sun = 2.0)), "a low sun stays below the text")
        assertEquals(1.0, shade(view(overlays = listOf(Overlay.SUN), sun = 60.0)), "a high sun sits behind the text")
        assertEquals(1.0, shade(view(overlays = listOf(Overlay.MOON), moon = 60.0)), "a high moon counts too")
        assertEquals(0.0, shade(view(SkyWeather.OVERCAST, listOf(Overlay.SUN), sun = 60.0)), "the weather hides the sun")
        val mid = shade(view(overlays = listOf(Overlay.SUN), sun = 30.0))
        assertTrue(mid > 0 && mid < 1)
        assertEquals(1.0, shade(view(overlays = listOf(Overlay.SUN, Overlay.MOON), sun = 2.0, moon = 60.0)), "the highest body decides")
    }

    @Test
    fun seedsWrapLikeJavaScript() {
        val a = SkyRandom(1)
        assertEquals("0.627074", "%.6f".format(Locale.ROOT, a.next()))
        assertEquals("0.002736", "%.6f".format(Locale.ROOT, a.next()))
        assertEquals("0.527447", "%.6f".format(Locale.ROOT, a.next()))
    }
}

/** Just enough of an SVG parser for the web renderer's output. */
internal object MiniSvg {
    private class Node(val name: String, val attrs: MutableList<Pair<String, String>> = mutableListOf(), val children: MutableList<Node> = mutableListOf()) {
        fun element(): SkyElement = SkyElement(name, attrs.toList(), children.map { it.element() })
    }

    fun parse(s: String): SkyElement? {
        var i = 0
        val stack = ArrayDeque(listOf(Node("#root")))
        while (i < s.length) {
            if (s[i] != '<') { i++; continue }
            i++
            if (s[i] == '/') {
                while (s[i] != '>') i++
                i++
                val done = stack.removeLast()
                stack.last().children += done
                continue
            }
            val name = StringBuilder()
            while (s[i] !in " />") { name.append(s[i]); i++ }
            val e = Node(name.toString())
            while (true) {
                while (s[i] == ' ') i++
                if (s[i] == '/') { i += 2; stack.last().children += e; break }
                if (s[i] == '>') { i++; stack.addLast(e); break }
                val key = StringBuilder()
                while (s[i] !in " =/>") { key.append(s[i]); i++ }
                val value = StringBuilder()
                if (s[i] == '=') {
                    i += 2
                    while (s[i] != '"') { value.append(s[i]); i++ }
                    i++
                }
                e.attrs += key.toString() to value.toString().replace("&quot;", "\"").replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&")
            }
        }
        return stack.first().children.firstOrNull()?.element()
    }
}
