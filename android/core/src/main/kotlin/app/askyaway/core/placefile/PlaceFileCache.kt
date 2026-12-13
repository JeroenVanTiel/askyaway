// On-disk cache of place files, one JSON envelope per city. The directory is injected (the app
// passes its own files directory), so core never decides where data lives. Port of the Swift cache.
package app.askyaway.core.placefile

import app.askyaway.core.sky.parseISO8601Millis
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.time.Instant
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

data class CachedPlace(val place: PlaceFile, val fetchedAt: Instant)

class PlaceFileCache(val directory: File) {
    @Serializable
    private data class Envelope(@SerialName("fetched_at") val fetchedAt: String, val place: PlaceFile)

    private fun file(cityId: String) = File(directory, "$cityId.json")

    fun store(place: PlaceFile, fetchedAt: Instant) {
        directory.mkdirs()
        val text = PlaceFile.json.encodeToString(Envelope.serializer(), Envelope(PlaceFile.stamp(fetchedAt), place))
        writeAtomically(file(place.city.id), text)
    }

    /** Null when there is no entry or it cannot be read (a corrupt entry is treated as missing). */
    fun load(cityId: String): CachedPlace? {
        val f = file(cityId)
        if (!f.exists()) return null
        return try {
            val envelope = PlaceFile.json.decodeFromString(Envelope.serializer(), f.readText())
            val ms = parseISO8601Millis(envelope.fetchedAt) ?: return null
            CachedPlace(envelope.place, Instant.ofEpochMilli(ms.toLong()))
        } catch (e: Exception) {
            null
        }
    }

    fun remove(cityId: String) {
        file(cityId).delete()
    }
}

/** Writes to a temporary file next to the target, then moves it over the target in one step. */
internal fun writeAtomically(target: File, text: String) {
    val tmp = File(target.parentFile, "${target.name}.tmp")
    tmp.writeText(text)
    Files.move(tmp.toPath(), target.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
}
