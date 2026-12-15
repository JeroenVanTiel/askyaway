package app.askyaway.android

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import android.net.Uri
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.remember
import app.askyaway.android.billing.PayOption
import app.askyaway.android.billing.RestoreResult
import app.askyaway.android.billing.Store
import app.askyaway.android.ui.paywall.PaywallScreen
import app.askyaway.core.billing.PlaceLimit
import kotlinx.coroutines.flow.drop
import androidx.activity.result.contract.ActivityResultContracts
import app.askyaway.android.moments.Moments
import app.askyaway.android.moments.PushTopics
import app.askyaway.android.moments.Reminders
import androidx.compose.runtime.LaunchedEffect
import app.askyaway.android.ui.skycard.SkyCardScreen
import app.askyaway.core.moments.MomentCandidate
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.glance.appwidget.updateAll
import app.askyaway.android.widget.SkyWidget
import androidx.compose.ui.graphics.Color
import androidx.lifecycle.lifecycleScope
import app.askyaway.android.ui.AppTheme
import app.askyaway.android.ui.day.TheirDayScreen
import app.askyaway.android.ui.day.androidDayText
import app.askyaway.android.ui.main.MainScreen
import app.askyaway.android.ui.main.spokenTemperature
import app.askyaway.android.ui.onboarding.HomeCityPicker
import app.askyaway.android.ui.onboarding.PlaceForm
import app.askyaway.android.ui.onboarding.WidgetPrompt
import app.askyaway.android.ui.settings.SettingsScreen
import app.askyaway.core.day.TheirDayModel
import app.askyaway.core.day.WakingHours
import app.askyaway.core.panel.SkyPanelModel
import app.askyaway.core.placefile.FetchTrigger
import app.askyaway.core.places.Place
import app.askyaway.core.places.PlaceCity
import app.askyaway.core.settings.AppSettings
import java.time.Instant
import java.time.ZoneId
import kotlinx.coroutines.launch

/**
 * S14 shell: onboarding, the widget prompt, the main screen and Their day from the stored places
 * and their cached place files, refetched on foreground (REQ-SKY-004), and settings.
 */
class MainActivity : ComponentActivity() {
    private val files by lazy { PlaceFiles(this) }
    private val store get() = files.store
    private val cache get() = files.cache
    private val settings by lazy { AppSettings(filesDir) }
    private val moments by lazy { Moments(this) }
    private val reminders by lazy { Reminders(this) }
    private val billing by lazy { Store.get(this) }
    /** Bumped after every write so the screens re-read the stores and the widget redraws. */
    private var version by mutableIntStateOf(0)
    /** The sky card on screen: place id and moment id (null for Send this sky), from a notification or Their day. */
    private var card by mutableStateOf<Pair<String, String?>?>(null)
    /** Moments waiting for the answer to the permission question. */
    private var waiting: List<MomentCandidate> = emptyList()
    private var asking = false
    /** Their day to open, from a reminder notification. */
    private var openPlace by mutableStateOf<String?>(null)

    // Play services (via Firebase) bring Fragment 1.1.0; its bug is in FragmentActivity, and this is a
    // ComponentActivity, so the result is delivered.
    @SuppressLint("InvalidFragmentVersionForActivityResult")
    private val askPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        settings.update { it.copy(notifyAsked = true) }
        if (granted) moments.post(waiting)
        waiting = emptyList()
        asking = false
        version++
    }

    /**
     * REQ-MOM-004: the permission is asked the first time a moment is ready or a reminder is planned,
     * never before. A moment that finds notifications off stays a quiet line in Their day.
     */
    private fun deliver(ready: List<MomentCandidate>, remindersPlanned: Boolean = false) {
        if (ready.isEmpty() && !remindersPlanned) return
        when {
            moments.canNotify() -> moments.post(ready)
            asking -> waiting = waiting + ready
            Build.VERSION.SDK_INT >= 33 && !settings.load().notifyAsked -> {
                waiting = ready
                asking = true
                askPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openCard(intent)
    }

    private fun openCard(intent: Intent?) {
        val place = intent?.getStringExtra(Moments.EXTRA_PLACE) ?: return
        val moment = intent.getStringExtra(Moments.EXTRA_MOMENT)
        if (moment != null) card = place to moment else openPlace = place
    }

    override fun onStart() {
        super.onStart()
        refresh(FetchTrigger.Foreground)
        lifecycleScope.launch { billing.refresh() }
    }

    /** Restore purchases: asks Play again and says what it found (REQ-PAY-001). */
    private suspend fun restore(): RestoreResult {
        val result = billing.refresh()
        val key = when (result) {
            RestoreResult.DONE -> "set.restore_done"
            RestoreResult.NONE -> "set.restore_none"
            RestoreResult.FAILED -> "set.restore_failed"
        }
        Toast.makeText(this, catalogue(key), Toast.LENGTH_SHORT).show()
        return result
    }

    private fun refresh(trigger: FetchTrigger) {
        lifecycleScope.launch {
            files.refresh(trigger)
            deliver(moments.process())
            version++
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) openCard(intent)
        val lookup: (String, Map<String, String>) -> String? = { key, args -> catalogueOrNull(key, args) }

        // The widget shows what the app stores: redraw it after every change (and every refresh).
        // Reminders follow every change too (REQ-DAY-005 to REQ-DAY-007).
        lifecycleScope.launch {
            snapshotFlow { version }.collect {
                SkyWidget().updateAll(this@MainActivity)
                if (reminders.schedule().isNotEmpty()) deliver(emptyList(), remindersPlanned = true)
                launch { PushTopics(this@MainActivity).sync() }
            }
        }

        // A purchase, a restore or an expiry changes locks, moment limits and the widget.
        lifecycleScope.launch { billing.premium.drop(1).collect { version++ } }

        setContent {
            val premium by billing.premium.collectAsState()
            var paywall by rememberSaveable { mutableStateOf(false) }
            var options by remember { mutableStateOf(emptyList<PayOption>()) }
            var busy by remember { mutableStateOf(false) }
            LaunchedEffect(paywall) { if (paywall && options.isEmpty()) options = billing.options() }
            LaunchedEffect(premium) { if (premium) paywall = false }
            var open by rememberSaveable { mutableStateOf<String?>(null) }
            LaunchedEffect(openPlace) {
                openPlace?.let { id ->
                    val all = store.places()
                    val lockedPlace = all.firstOrNull { it.id == id }?.let { PlaceLimit.isLocked(it, all, premium) } == true
                    if (lockedPlace) paywall = true else open = id
                    card = null
                    openPlace = null
                }
            }
            var adding by rememberSaveable { mutableStateOf(false) }
            // null = closed, "main" = settings, "home" = home city search.
            var settingsPage by rememberSaveable { mutableStateOf<String?>(null) }
            val places = version.let { store.places() }
            // REQ-PLC-003: on free, places after the first two created are kept but locked.
            val locked = places.filter { PlaceLimit.isLocked(it, places, premium) }.map { it.id }.toSet()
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

            AppTheme {
                val place = open?.let { id -> places.firstOrNull { it.id == id && it.id !in locked } }
                val cardModel = card?.let { (placeId, momentId) ->
                    if (momentId == null) moments.skyNow(placeId) else moments.card(placeId, momentId)
                }
                when {
                    cardModel != null -> {
                        BackHandler { card = null }
                        SkyCardScreen(cardModel) { card = null }
                    }
                    paywall -> {
                        BackHandler { paywall = false }
                        PaywallScreen(
                            options = options, busy = busy,
                            onBuy = { billing.buy(this@MainActivity, it) },
                            onRestore = { lifecycleScope.launch { busy = true; restore(); busy = false } },
                            onClose = { paywall = false },
                        )
                    }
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
                            onRemove = { p -> store.delete(p.id); moments.forget(p.id); version++ },
                            onChangePlace = { p -> store.update(p); version++ },
                            onRestore = { lifecycleScope.launch { restore() } },
                            onManageSubscription = billing.subscription?.takeIf { premium }?.let {
                                { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(billing.manageUrl()))) }
                            },
                            notificationsOff = (current.notifyAsked || Build.VERSION.SDK_INT < 33) && !moments.canNotify(),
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
                            quietMoments = moments.quiet(place.id),
                            quietTitle = text.optional("theirday.quiet_moments"),
                            onOpenMoment = { momentId -> card = place.id to momentId },
                            sendSkyLabel = text.optional("theirday.send_sky"),
                            onSendSky = { card = place.id to null },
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
                        home = home,
                        onOpen = { if (it in locked) paywall = true else open = it },
                        onSettings = { settingsPage = "main" },
                        onAdd = { if (PlaceLimit.canAdd(places, premium)) adding = true else paywall = true },
                        locked = locked,
                    )
                }
            }
        }
    }
}

/** "#RRGGBB" from the sky model to a Compose colour. */
internal fun parseHex(hex: String): Color = Color(0xFF000000 or hex.substring(1).toLong(16))
