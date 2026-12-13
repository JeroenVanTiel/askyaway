package app.askyaway.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import app.askyaway.android.ui.LocalPalette
import app.askyaway.android.ui.day.TheirDayScreen
import app.askyaway.android.ui.day.androidDayText
import app.askyaway.android.ui.main.MainScreen
import app.askyaway.android.ui.main.spokenTemperature
import app.askyaway.android.ui.palette
import app.askyaway.core.day.TheirDayModel
import app.askyaway.core.day.WakingHours
import app.askyaway.core.panel.SkyPanelModel
import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.placefile.PlaceFileCache
import app.askyaway.core.places.Place
import app.askyaway.core.places.PlaceStore
import app.askyaway.core.places.WakingWindow
import java.io.File
import java.time.Instant
import java.time.ZoneId

/**
 * S14 shell: the main screen from the stored places and their cached place files. Onboarding,
 * settings and fetching come next; until then those actions do nothing.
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
        fun hours(place: Place) = place.wakingWindow(WakingWindow.STANDARD).let { WakingHours(it.start, it.end) }
        setContent {
            var open by rememberSaveable { mutableStateOf<String?>(null) }
            CompositionLocalProvider(LocalPalette provides palette()) {
                val place = open?.let { id -> store.places().firstOrNull { it.id == id } }
                if (place != null) {
                    BackHandler { open = null }
                    val text = androidDayText(this@MainActivity)
                    TheirDayScreen(
                        TheirDayModel.make(
                            place.name, place.city, cache.load(place.city.id)?.place, Instant.now(), TemperatureUnit.CELSIUS,
                            home, WakingHours.STANDARD, hours(place), text,
                        ),
                        next24Title = text.optional("theirday.next_24_hours"),
                    )
                } else {
                    MainScreen(
                        panels = { now ->
                            store.places().map { place ->
                                SkyPanelModel.make(
                                    id = place.id, name = place.name, city = place.city, file = cache.load(place.city.id)?.place,
                                    now = now, unit = TemperatureUnit.CELSIUS, home = home, homeHours = WakingHours.STANDARD,
                                    placeHours = hours(place), lookup = lookup,
                                    spokenTemperature = { d, unit -> spokenTemperature(d, unit) },
                                )
                            }
                        },
                        home = home, onOpen = { open = it }, onSettings = {}, onAdd = {},
                    )
                }
            }
        }
    }
}

/** "#RRGGBB" from the sky model to a Compose colour. */
internal fun parseHex(hex: String): Color = Color(0xFF000000 or hex.substring(1).toLong(16))
