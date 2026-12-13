// CRUD and ordering for places, persisted as one JSON file in an injected directory (the app passes
// its files directory, which Android Auto Backup includes). Never synced anywhere (REQ-PLC-004).
package app.askyaway.core.places

import app.askyaway.core.placefile.writeAtomically
import app.askyaway.core.sky.formatISO8601Seconds
import java.io.File
import java.time.Instant
import java.util.UUID
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json

class PlaceStore(private val directory: File) {
    private val file = File(directory, "places.json")
    private val photos = File(directory, "place-photos")
    private val json = Json { ignoreUnknownKeys = true }
    private val serializer = ListSerializer(Place.serializer())

    /** All places in display order. */
    fun places(): List<Place> {
        if (!file.exists()) return emptyList()
        return json.decodeFromString(serializer, file.readText()).sortedWith(compareBy({ it.order }, { it.createdAt }))
    }

    fun add(name: String, city: PlaceCity, wakingWindow: WakingWindow? = null, now: Instant = Instant.now()): Place {
        val list = places()
        val place = Place(
            id = UUID.randomUUID().toString(), name = name, city = city, wakingWindowOverride = wakingWindow,
            order = (list.lastOrNull()?.order ?: -1) + 1, createdAt = formatISO8601Seconds(now.toEpochMilli().toDouble()),
        )
        write(list + place)
        return place
    }

    /** Replaces the place with the same id (rename, other city, waking window, reminder, number). */
    fun update(place: Place) {
        val list = places()
        require(list.any { it.id == place.id }) { "no place ${place.id}" }
        write(list.map { if (it.id == place.id) place else it })
    }

    fun delete(id: String) {
        renumber(places().filter { it.id != id })
        photoFile(id).delete()
    }

    /** Same semantics as a list editor's move: [from] indices move to before [to]. */
    fun move(from: Set<Int>, to: Int) {
        val list = places().toMutableList()
        val moving = from.sorted().map { list[it] }
        val before = from.count { it < to }
        for (i in from.sortedDescending()) list.removeAt(i)
        list.addAll(to - before, moving)
        renumber(list)
    }

    fun setPhoto(id: String, bytes: ByteArray?) {
        val f = photoFile(id)
        if (bytes == null) { f.delete(); return }
        photos.mkdirs()
        f.writeBytes(bytes)
    }

    fun photo(id: String): ByteArray? = photoFile(id).takeIf { it.exists() }?.readBytes()

    private fun photoFile(id: String) = File(photos, "$id.jpg")

    private fun renumber(list: List<Place>) = write(list.mapIndexed { i, p -> if (p.order == i) p else p.copy(order = i) })

    private fun write(list: List<Place>) {
        directory.mkdirs()
        writeAtomically(file, json.encodeToString(serializer, list))
    }
}
