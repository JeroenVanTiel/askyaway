package app.askyaway.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.lifecycle.lifecycleScope
import app.askyaway.android.ui.LocalPalette
import app.askyaway.android.ui.day.TheirDayScreen
import app.askyaway.android.ui.day.androidDayText
import app.askyaway.android.ui.main.MainScreen
import app.askyaway.android.ui.main.spokenTemperature
import app.askyaway.android.ui.onboarding.HomeCityPicker
import app.askyaway.android.ui.onboarding.PlaceForm
import app.askyaway.android.ui.onboarding.WidgetPrompt
import app.askyaway.android.ui.palette
import app.askyaway.android.ui.settings.SettingsScreen
import app.askyaway.core.day.TheirDayModel
import app.askyaway.core.day.WakingHours
import app.askyaway.core.panel.SkyPanelModel
import app.askyaway.core.placefile.FetchTrigger
import app.askyaway.core.placefile.PlaceFileCache
import app.askyaway.core.placefile.PlaceFileService
import app.askyaway.core.places.Place
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.places.PlaceStore
import app.askyaway.core.settings.AppSettings
import java.io.File
import java.time.Instant
import java.time.ZoneId
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/**
 * S14 shell: onboarding, the widget prompt, the main screen and Their day from the stored places
 * and their cached place files, refetched on foreground (REQ-SKY-004), and settings.
 */
class MainActivity : ComponentActivity() {
    private val store by lazy { PlaceStore(filesDir) }
    private val settings by lazy { AppSettings(filesDir) }
    // Not backed up (only places and photos are), but kept across launches for offline use (NFR-006).
    private val cache by lazy { PlaceFileCache(File(noBackupFilesDir, "place-files")) }
    private val service by lazy { PlaceFileService(BASE_URL, UrlHttpClient(), cache) }
    /** Bumped after every write so the screens re-read the stores. */
    private var version by mutableIntStateOf(0)

    override fun onStart() {
        super.onStart()
        refresh(FetchTrigger.Foreground)
    }

    /** One request per distinct city; only the city id goes over the wire. Failures keep the cache. */
    private fun refresh(trigger: FetchTrigger) {
        lifecycleScope.launch {
            for (cityId in store.places().map { it.city.id }.distinct()) {
                try {
                    service.place(cityId, trigger)
                } catch (e: CancellationException) {
                    throw e
                } catch (_: Exception) {
                    // Offline or a server error: the cached copy and the stale label carry on.
                }
            }
            version++
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val lookup: (String, Map<String, String>) -> String? = { key, args -> catalogueOrNull(key, args) }

        setContent {
            var open by rememberSaveable { mutableStateOf<String?>(null) }
            var adding by rememberSaveable { mutableStateOf(false) }
            // null = closed, "main" = settings, "home" = home city search.
            var settingsPage by rememberSaveable { mutableStateOf<String?>(null) }
            val places = version.let { store.places() }
            val current = settings.load()
            val home = current.homeCity?.let { ZoneId.of(it.tz) } ?: ZoneId.systemDefault()
            val homeHours = current.defaultWakingWindow.let { WakingHours(it.start, it.end) }
            fun hours(place: Place) = place.wakingWindow(current.defaultWakingWindow).let { WakingHours(it.start, it.end) }
            fun add(name: String, city: PlaceCity) {
                store.add(name, city, now = Instant.now())
                adding = false
                version++
                refresh(FetchTrigger.Scheduled)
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
                    settingsPage == "home" -> {
                        BackHandler { settingsPage = "main" }
                        HomeCityPicker { city -> settings.update { it.copy(homeCity = city) }; settingsPage = "main"; version++ }
                    }
                    settingsPage == "main" -> {
                        BackHandler { settingsPage = null }
                        SettingsScreen(
                            settings = current, places = places,
                            onChange = { change -> settings.update(change); version++ },
                            onChangeHomeCity = { settingsPage = "home" },
                            onRemove = { p -> store.delete(p.id); version++ },
                        )
                    }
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
                        home = home, onOpen = { open = it }, onSettings = { settingsPage = "main" }, onAdd = { adding = true },
                    )
                }
            }
        }
    }
}

private const val BASE_URL = "https://data.askyaway.app"

/** "#RRGGBB" from the sky model to a Compose colour. */
internal fun parseHex(hex: String): Color = Color(0xFF000000 or hex.substring(1).toLong(16))
