package app.askyaway.android

import android.content.Context
import app.askyaway.core.citysearch.CitySearch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** The bundled city index (REQ-PLC-002), loaded once off the main thread. Searches never touch the network. */
object CityIndex {
    /** The build bundles data/city-index.v1.json.gz; AGP unpacks .gz assets and deflates them in the APK. */
    private const val ASSET = "city-index.v1.json"
    private val lock = Mutex()
    @Volatile private var search: CitySearch? = null

    suspend fun load(context: Context): CitySearch = search ?: lock.withLock {
        search ?: withContext(Dispatchers.Default) {
            val bytes = context.assets.open(ASSET).use { it.readBytes() }
            CitySearch(bytes)
        }.also { search = it }
    }
}
