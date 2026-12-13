package app.askyaway.core.places

import app.askyaway.core.citysearch.CityResult
import app.askyaway.core.sky.SkyLand
import java.io.File
import java.nio.file.Files
import java.time.Instant
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertNull

/** CRUD and reorder for the on-device place store (REQ-PLC-004). Port of the Swift PlaceStoreTests. */
class PlaceStoreTest {
    private val dir: File = Files.createTempDirectory("askyaway-places").toFile()
    private val cebu = PlaceCity("1717512", "Cebu City", "Central Visayas", "PH", 10.3157, 123.8854, "Asia/Manila", SkyLand.COAST)
    private val krakow = PlaceCity("3094802", "Kraków", "Lesser Poland", "PL", 50.0614, 19.9366, "Europe/Warsaw")
    private val t0 = Instant.parse("2026-12-13T10:00:00Z")

    @AfterTest
    fun cleanUp() {
        dir.deleteRecursively()
    }

    @Test
    fun addStoresAllFields() {
        val store = PlaceStore(dir)
        val p = store.add("Mama", cebu, WakingWindow(6 * 60, 22 * 60), now = t0)
        val loaded = store.places().single()
        assertEquals(p, loaded)
        assertEquals("Mama", loaded.name)
        assertEquals(cebu, loaded.city)
        assertEquals(WakingWindow(360, 1320), loaded.wakingWindowOverride)
        assertEquals(0, loaded.order)
        assertEquals("2026-12-13T10:00:00Z", loaded.createdAt)
        assertFalse(loaded.awakeReminder)
        assertNull(loaded.callNumber)
    }

    @Test
    fun wakingWindowFallsBackToTheDefault() {
        val p = PlaceStore(dir).add("Oma", krakow, now = t0)
        assertNull(p.wakingWindowOverride)
        assertEquals(WakingWindow.STANDARD, p.wakingWindow(WakingWindow.STANDARD))
    }

    @Test
    fun newPlacesAppendInOrder() {
        val store = PlaceStore(dir)
        store.add("A", cebu, now = t0)
        store.add("B", krakow, now = t0.plusSeconds(1))
        store.add("C", cebu, now = t0.plusSeconds(2))
        assertEquals(listOf("A" to 0, "B" to 1, "C" to 2), store.places().map { it.name to it.order })
    }

    @Test
    fun updateRenamesAndChangesCity() {
        val store = PlaceStore(dir)
        val p = store.add("A", cebu, now = t0)
        store.update(p.copy(name = "Anna", city = krakow, awakeReminder = true))
        val q = store.places().single()
        assertEquals("Anna", q.name)
        assertEquals("3094802", q.city.id)
        assertEquals(true, q.awakeReminder)
        assertFailsWith<IllegalArgumentException> { store.update(p.copy(id = "missing")) }
    }

    @Test
    fun deleteRemovesAndCompactsOrder() {
        val store = PlaceStore(dir)
        store.add("A", cebu, now = t0)
        val b = store.add("B", krakow, now = t0.plusSeconds(1))
        store.add("C", cebu, now = t0.plusSeconds(2))
        store.delete(b.id)
        assertEquals(listOf("A" to 0, "C" to 1), store.places().map { it.name to it.order })
    }

    @Test
    fun moveReordersLikeAListEditor() {
        val store = PlaceStore(dir)
        for ((i, n) in listOf("A", "B", "C", "D").withIndex()) store.add(n, cebu, now = t0.plusSeconds(i.toLong()))
        store.move(setOf(0), 3) // A before D
        assertEquals(listOf("B", "C", "A", "D"), store.places().map { it.name })
        store.move(setOf(3), 0) // D to the top
        assertEquals(listOf("D", "B", "C", "A"), store.places().map { it.name })
        store.move(setOf(1, 2), 4) // B and C to the end
        assertEquals(listOf("D", "A", "B", "C"), store.places().map { it.name })
        assertEquals(listOf(0, 1, 2, 3), store.places().map { it.order })
    }

    @Test
    fun placesSurviveReopeningTheStoreFile() {
        PlaceStore(dir).add("A", cebu, now = t0)
        assertEquals(listOf("A"), PlaceStore(dir).places().map { it.name })
    }

    @Test
    fun photoIsKeptApartAndRemovedWithThePlace() {
        val store = PlaceStore(dir)
        val p = store.add("A", cebu, now = t0)
        store.setPhoto(p.id, byteArrayOf(1, 2, 3))
        assertContentEquals(byteArrayOf(1, 2, 3), store.photo(p.id))
        store.delete(p.id)
        assertNull(store.photo(p.id))
    }

    @Test
    fun placeCityFromSearchResult() {
        val r = CityResult(1717512, "Cebu City", "Central Visayas", "PH", 10.3157, 123.8854, "Asia/Manila", 922_611, SkyLand.COAST)
        assertEquals(cebu, PlaceCity.from(r))
    }
}
