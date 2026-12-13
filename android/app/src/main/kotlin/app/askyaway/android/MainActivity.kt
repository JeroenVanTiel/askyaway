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
import app.askyaway.android.ui.onboarding.PlaceForm
import app.askyaway.android.ui.onboarding.WidgetPrompt
import app.askyaway.android.ui.palette
import app.askyaway.core.day.TheirDayModel
import app.askyaway.core.day.WakingHours
import app.askyaway.core.panel.SkyPanelModel
import app.askyaway.core.placefile.PlaceFileCache
import app.askyaway.core.places.Place
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.places.PlaceStore
import app.askyaway.core.settings.AppSettings
import java.io.File
import java.time.Instant
import java.time.ZoneId

/**
 * S14 shell: onboarding, the widget prompt, the main screen and Their day from the stored places
 * and their cached place files. Settings and fetching come next; until then those do nothing.
 */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val store = PlaceStore(filesDir)
        val settings = AppSettings(filesDir)
        // Not backed up (only places and photos are), but kept across launches for offline use (NFR-006).
        val cache = PlaceFileCache(File(noBackupFilesDir, "place-files"))
        val lookup: (String, Map<String, String>) -> String? = { key, args -> catalogueOrNull(key, args) }

        setContent {
            // Bumped after every write so the screens re-read the stores.
            var version by rememberSaveable { mutableStateOf(0) }
            var open by rememberSaveable { mutableStateOf<String?>(null) }
            var adding by rememberSaveable { mutableStateOf(false) }
            val places = version.let { store.places() }
            val current = settings.load()
            val home = current.homeCity?.let { ZoneId.of(it.tz) } ?: ZoneId.systemDefault()
            val homeHours = current.defaultWakingWindow.let { WakingHours(it.start, it.end) }
            fun hours(place: Place) = place.wakingWindow(current.defaultWakingWindow).let { WakingHours(it.start, it.end) }
            fun add(name: String, city: PlaceCity) {
                store.add(name, city, now = Instant.now())
                adding = false
                version++
            }

            CompositionLocalProvider(LocalPalette provides palette()) {
                val place = open?.let { id -> places.firstOrNull { it.id == id } }
                when {
                    places.isEmpty() || adding -> {
                        if (adding) BackHandler { adding = false }
                        PlaceForm(
                            onLoaded = { search ->
                                // REQ-ONB-001: home defaults to the largest city in the phone's time zone.
                                if (settings.load().homeCity == null) {
                                    search.largestCity(ZoneId.systemDefault().id)?.let { c ->
                                        settings.update { it.copy(homeCity = PlaceCity.from(c)) }
                                    }
                                }
                            },
                            onAdd = ::add,
                        )
                    }
                    !current.widgetPromptSeen -> WidgetPrompt { settings.update { it.copy(widgetPromptSeen = true) }; version++ }
                    place != null -> {
                        BackHandler { open = null }
                        val text = androidDayText(this@MainActivity)
                        TheirDayScreen(
                            TheirDayModel.make(
                                place.name, place.city, cache.load(place.city.id)?.place, Instant.now(), current.temperatureUnit,
                                home, homeHours, hours(place), text,
                            ),
                            next24Title = text.optional("theirday.next_24_hours"),
                        )
                    }
                    else -> MainScreen(
                        panels = { now ->
                            places.map { p ->
                                SkyPanelModel.make(
                                    id = p.id, name = p.name, city = p.city, file = cache.load(p.city.id)?.place,
                                    now = now, unit = current.temperatureUnit, home = home, homeHours = homeHours,
                                    placeHours = hours(p), lookup = lookup,
                                    spokenTemperature = { d, unit -> spokenTemperature(d, unit) },
                                )
                            }
                        },
                        home = home, onOpen = { open = it }, onSettings = {}, onAdd = { adding = true },
                    )
                }
            }
        }
    }
}

/** "#RRGGBB" from the sky model to a Compose colour. */
internal fun parseHex(hex: String): Color = Color(0xFF000000 or hex.substring(1).toLong(16))
