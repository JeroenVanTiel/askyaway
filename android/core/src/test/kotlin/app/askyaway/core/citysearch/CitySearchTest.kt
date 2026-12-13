package app.askyaway.core.citysearch

import app.askyaway.core.sky.SkyLand
import java.io.File
import java.util.zip.GZIPInputStream
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * Golden tests for the Kotlin city search against /fixtures/city-search.json and the shipped
 * city index (data/city-index.v1.json.gz, decompressed here). No networking.
 */
class CitySearchTest {
    companion object {
        /** Loaded once: decoding 170k rows is the slow part and is not what the tests measure. */
        val search: CitySearch by lazy {
            val path = System.getProperty("askyaway.cityIndex") ?: error("askyaway.cityIndex is not set")
            CitySearch(GZIPInputStream(File(path).inputStream()).use { it.readBytes() })
        }
    }

    @Test
    fun goldenFixtureCases() {
        val text = javaClass.getResource("/city-search.json")!!.readText()
        val golden = Json.parseToJsonElement(text).jsonArray.map { it.jsonObject }
        assertTrue(golden.size >= 15)
        assertTrue(golden.any { it.getValue("expected_top_ids").jsonArray.isEmpty() })
        for (c in golden) {
            val query = c.getValue("query").jsonPrimitive.content
            val expected = c.getValue("expected_top_ids").jsonArray.map { it.jsonPrimitive.long }
            val note = c.getValue("note").jsonPrimitive.content
            val ids = search.search(query).map { it.id }
            if (expected.isEmpty()) {
                assertEquals(emptyList(), ids, "\"$query\": $note")
            } else {
                assertEquals(expected, ids.take(expected.size), "\"$query\": $note")
            }
        }
    }

    @Test
    fun resultShape() {
        val first = assertNotNull(search.search("Vanc").firstOrNull())
        assertEquals(6173331L, first.id)
        assertEquals("Vancouver", first.name)
        assertEquals("CA", first.country)
        assertEquals("British Columbia", first.admin1)
        assertEquals("America/Vancouver", first.tz)
        assertEquals(49.2497, first.lat, 0.01)
        assertEquals(-123.1193, first.lon, 0.01)
        assertTrue(first.population > 500_000)
    }

    @Test
    fun queryContainingPipeReturnsNothing() {
        assertEquals(emptyList(), search.search("vanc|keulen"))
        assertEquals(emptyList(), search.search("|"))
    }

    @Test
    fun whitespaceOnlyQueryReturnsNothing() {
        assertEquals(emptyList(), search.search(" \t\n "))
    }

    @Test
    fun limitIsRespected() {
        assertEquals(3, search.search("a", limit = 3).size)
        assertEquals(emptyList(), search.search("a", limit = 0))
        assertTrue(search.search("a").size <= 10)
    }

    @Test
    fun decomposedAndComposedQueriesAgree() {
        val composed = search.search("Krak\u00F3w").map { it.id }
        val decomposed = search.search("Krako\u0301w").map { it.id }
        assertTrue(composed.isNotEmpty())
        assertEquals(composed, decomposed)
    }

    @Test
    fun largestCityPrefersTheNamesake() {
        assertEquals("Amsterdam", search.largestCity("Europe/Amsterdam")?.name)
        assertEquals(null, search.largestCity("Not/AZone"))
    }

    @Test
    fun rejectsGzippedInputWithAClearError() {
        assertFailsWith<CitySearchException.GzippedInput> { CitySearch(byteArrayOf(0x1f, 0x8b.toByte(), 0x08, 0x00)) }
    }

    @Test
    fun landCodeMapsToALandscapeMissingOrUnknownIsHills() {
        val json = """{"v":1,"generated_at":"x","attribution":"x","tz":["UTC"],"admin1":[],"cities":[""" +
            """[1,"Alpa","alpa","AA",null,0,0,0,30,1],[2,"Alpb","alpb","AA",null,0,0,0,20,4],""" +
            """[3,"Alpc","alpc","AA",null,0,0,0,10],[4,"Alpd","alpd","AA",null,0,0,0,5,9]]}"""
        val s = CitySearch(json.encodeToByteArray())
        assertEquals(listOf(SkyLand.MOUNTAINS, SkyLand.CITY, SkyLand.HILLS, SkyLand.HILLS), s.search("alp").map { it.land })
    }

    @Test
    fun rejectsUnsupportedVersion() {
        val json = """{"v":2,"generated_at":"x","attribution":"x","tz":[],"admin1":[],"cities":[]}"""
        assertFailsWith<CitySearchException.UnsupportedVersion> { CitySearch(json.encodeToByteArray()) }
    }

    @Test
    fun foldMatchesReference() {
        assertEquals("tromso", foldSearchText("Tromsø"))
        assertEquals("krakow", foldSearchText("Kraków"))
        assertEquals("strasse", foldSearchText("Straße"))
        assertEquals("lodz", foldSearchText("Łódź"))
        assertEquals("thorshofn", foldSearchText("Þórshöfn"))
        assertEquals("aero", foldSearchText("Ærø"))
        assertEquals("da nang", foldSearchText("Đà Nẵng"))
        assertEquals("  keep spaces ", foldSearchText("  keep spaces "))
    }

    /** Records the 4-character query time on this machine; the device measurement comes with the app. */
    @Test
    fun fourCharacterQueryTime() {
        fun time(q: String, runs: Int): Double {
            search.search(q) // warm-up
            val start = System.nanoTime()
            repeat(runs) { search.search(q) }
            return (System.nanoTime() - start) / 1e6 / runs
        }
        val typical = time("vanc", 20)
        val fullScan = time("zzzq", 5)
        println("CITY SEARCH 4-char query: typical(\"vanc\")=$typical ms, full-scan(\"zzzq\")=$fullScan ms, rows=${search.cityCount}")
        assertTrue(fullScan < 500, "a full scan should stay well under half a second")
    }
}
