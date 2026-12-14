package app.askyaway.android

import android.content.Context
import app.askyaway.core.placefile.FetchTrigger
import app.askyaway.core.placefile.PlaceFileCache
import app.askyaway.core.placefile.PlaceFileService
import app.askyaway.core.places.PlaceStore
import java.io.File
import kotlin.coroutines.cancellation.CancellationException

/** The places, their cached place files and the fetch from data.askyaway.app, shared by the app and the widget. */
class PlaceFiles(context: Context) {
    private val app = context.applicationContext
    val store = PlaceStore(app.filesDir)
    // Not backed up (only places and photos are), but kept across launches for offline use (NFR-006).
    val cache = PlaceFileCache(File(app.noBackupFilesDir, "place-files"))
    private val service = PlaceFileService(BASE_URL, UrlHttpClient(), cache)

    /**
     * One request per distinct city, when [trigger] asks for it (FetchPolicy: Scheduled waits 3 h).
     * Only the city id goes over the wire. Failures keep the cache.
     */
    suspend fun refresh(trigger: FetchTrigger) {
        for (cityId in store.places().map { it.city.id }.distinct()) refresh(cityId, trigger)
    }

    suspend fun refresh(cityId: String, trigger: FetchTrigger) {
        try {
            service.place(cityId, trigger)
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            // Offline or a server error: the cached copy and the stale label carry on.
        }
    }

    private companion object {
        const val BASE_URL = "https://data.askyaway.app"
    }
}
