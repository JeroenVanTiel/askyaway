package app.askyaway.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import app.askyaway.android.ui.LocalPalette
import app.askyaway.android.ui.main.MainScreen
import app.askyaway.android.ui.main.spokenTemperature
import app.askyaway.android.ui.palette
import app.askyaway.core.day.WakingHours
import app.askyaway.core.panel.SkyPanelModel
import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.placefile.PlaceFileCache
import app.askyaway.core.places.PlaceStore
import java.io.File
import java.time.ZoneId

/**
 * S14 shell: the main screen from the stored places and their cached place files. Onboarding,
 * Their day, settings and fetching come next; until then the actions do nothing.
 */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val store = PlaceStore(filesDir)
        // Not backed up (only places and photos are), but kept across launches for offline use (NFR-006).
        val cache = PlaceFileCache(File(noBackupFilesDir, "place-files"))
        val home = ZoneId.systemDefault()
        val lookup: (String, Map<String, String>) -> String? = { key, args -> catalogueOrNull(key, args) }
        setContent {
            CompositionLocalProvider(LocalPalette provides palette()) {
                MainScreen(
                    panels = { now ->
                        store.places().map { place ->
                            val window = place.wakingWindow(app.askyaway.core.places.WakingWindow.STANDARD)
                            SkyPanelModel.make(
                                id = place.id, name = place.name, city = place.city, file = cache.load(place.city.id)?.place,
                                now = now, unit = TemperatureUnit.CELSIUS, home = home, homeHours = WakingHours.STANDARD,
                                placeHours = WakingHours(window.start, window.end), lookup = lookup,
                                spokenTemperature = { d, unit -> spokenTemperature(d, unit) },
                            )
                        }
                    },
                    home = home, onOpen = {}, onSettings = {}, onAdd = {},
                )
            }
        }
    }
}

/** "#RRGGBB" from the sky model to a Compose colour. */
internal fun parseHex(hex: String): Color = Color(0xFF000000 or hex.substring(1).toLong(16))
