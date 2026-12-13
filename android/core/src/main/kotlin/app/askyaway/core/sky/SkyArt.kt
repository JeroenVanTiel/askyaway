package app.askyaway.core.sky

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.double
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

/** assets/sky/sky.v3.json: shapes and motion of sky art v3, shared with the web and iOS renderers. */
class SkyArt(
    val design: Design,
    val weather: Map<String, Weather>,
    val clouds: Map<String, Double>,
    val lanes: Map<String, Double>,
    val bodies: Bodies,
    val rain: Map<String, Double>,
    val snow: Map<String, Double>,
    val fog: Map<String, Double>,
    val thunder: Thunder,
    val hail: Hail,
    val heat: Map<String, Double>,
    val glaze: String,
    val ground: Ground,
) {
    class Design(val w: Double, val size: Double, val stillS: Double)

    class Weather(
        val up: List<String>? = null,
        val low: List<String>? = null,
        val size: Double? = null,
        val speed: Double? = null,
        val rain: List<Double>? = null,
        val snow: List<Double>? = null,
        val flake: Double? = null,
        val snowWind: Boolean = false,
        val hail: Boolean = false,
        val flash: Boolean = false,
        val glaze: Boolean = false,
        val wind: Boolean = false,
        val storm: Boolean = false,
        val heat: Boolean = false,
        val fog: Double? = null,
        val hideBodies: Boolean = false,
    )

    class Bodies(
        val sun: Map<String, String>,
        val sunR: Double,
        val heatScale: Double,
        val halo: Double,
        val haloOpacity: Double,
        val moon: String,
        val moonR: Double,
        val moonDarkOpacity: Double,
        val stars: Double,
        val starOpacity: Double,
        val starRows: Double,
        val starCols: Double,
        val starTop: Double,
    )

    class Thunder(val bolt: String, val boltScale: Double, val flash: Double, val flashColour: String, val path: String)

    class Hail(val count: Double, val size: Double, val resting: Int, val colour: String, val edge: String)

    class Tinted(val day: String, val night: String, val mix: Double, val farMix: Double?)

    class Block(val x: Double, val w: Double, val h: Double, val dome: Boolean)

    class City(
        val day: String,
        val night: String,
        val mix: Double,
        val desat: Double,
        val base: Double,
        val lights: Int,
        val light: String,
        val blocks: List<Block>,
    )

    class Ground(val arc: List<Double>, val farMix: Double, val sea: Tinted, val sand: Tinted, val city: City)

    companion object {
        fun parse(text: String): SkyArt {
            val o = Json.parseToJsonElement(text).jsonObject
            fun JsonObject.d(k: String) = getValue(k).jsonPrimitive.double
            fun JsonObject.s(k: String) = getValue(k).jsonPrimitive.content
            fun JsonObject.numbers(): Map<String, Double> = mapValues { it.value.jsonPrimitive.double }
            fun JsonObject.flag(k: String) = get(k)?.jsonPrimitive?.booleanOrNull ?: false
            fun JsonObject.doubles(k: String) = (get(k) as? JsonArray)?.map { it.jsonPrimitive.double }
            fun JsonObject.strings(k: String) = (get(k) as? JsonArray)?.map { it.jsonPrimitive.content }
            fun tinted(t: JsonObject) = Tinted(t.s("day"), t.s("night"), t.d("mix"), t["far_mix"]?.jsonPrimitive?.doubleOrNull)

            val design = o.getValue("design").jsonObject
            val bodies = o.getValue("bodies").jsonObject
            val thunder = o.getValue("thunder").jsonObject
            val hail = o.getValue("hail").jsonObject
            val ground = o.getValue("ground").jsonObject
            val city = ground.getValue("city").jsonObject
            return SkyArt(
                design = Design(design.d("w"), design.d("size"), design.d("still_s")),
                weather = o.getValue("weather").jsonObject.mapValues { (_, v) ->
                    val w = v.jsonObject
                    Weather(
                        up = w.strings("up"), low = w.strings("low"),
                        size = w["size"]?.jsonPrimitive?.double, speed = w["speed"]?.jsonPrimitive?.double,
                        rain = w.doubles("rain"), snow = w.doubles("snow"), flake = w["flake"]?.jsonPrimitive?.double,
                        snowWind = w.flag("snow_wind"), hail = w.flag("hail"), flash = w.flag("flash"),
                        glaze = w.flag("glaze"), wind = w.flag("wind"), storm = w.flag("storm"), heat = w.flag("heat"),
                        fog = w["fog"]?.jsonPrimitive?.double, hideBodies = w.flag("hide_bodies"),
                    )
                },
                clouds = o.getValue("clouds").jsonObject.numbers(),
                lanes = o.getValue("lanes").jsonObject.numbers(),
                bodies = Bodies(
                    sun = bodies.getValue("sun").jsonObject.mapValues { it.value.jsonPrimitive.content },
                    sunR = bodies.d("sun_r"), heatScale = bodies.d("heat_scale"), halo = bodies.d("halo"),
                    haloOpacity = bodies.d("halo_opacity"), moon = bodies.s("moon"), moonR = bodies.d("moon_r"),
                    moonDarkOpacity = bodies.d("moon_dark_opacity"), stars = bodies.d("stars"),
                    starOpacity = bodies.d("star_opacity"), starRows = bodies.d("star_rows"),
                    starCols = bodies.d("star_cols"), starTop = bodies.d("star_top"),
                ),
                rain = o.getValue("rain").jsonObject.numbers(),
                snow = o.getValue("snow").jsonObject.numbers(),
                fog = o.getValue("fog").jsonObject.numbers(),
                thunder = Thunder(thunder.s("bolt"), thunder.d("bolt_scale"), thunder.d("flash"), thunder.s("flash_colour"), thunder.s("path")),
                hail = Hail(hail.d("count"), hail.d("size"), hail.getValue("resting").jsonPrimitive.int, hail.s("colour"), hail.s("edge")),
                heat = o.getValue("heat").jsonObject.numbers(),
                glaze = o.s("glaze"),
                ground = Ground(
                    arc = ground.getValue("arc").jsonArray.map { it.jsonPrimitive.double },
                    farMix = ground.d("far_mix"),
                    sea = tinted(ground.getValue("sea").jsonObject),
                    sand = tinted(ground.getValue("sand").jsonObject),
                    city = City(
                        day = city.s("day"), night = city.s("night"), mix = city.d("mix"), desat = city.d("desat"),
                        base = city.d("base"), lights = city.getValue("lights").jsonPrimitive.int, light = city.s("light"),
                        blocks = city.getValue("blocks").jsonArray.map { b ->
                            val a = b.jsonArray
                            Block(
                                a[0].jsonPrimitive.double, a[1].jsonPrimitive.double, a[2].jsonPrimitive.double,
                                a.getOrNull(3)?.jsonPrimitive?.content == "dome",
                            )
                        },
                    ),
                ),
            )
        }
    }
}
