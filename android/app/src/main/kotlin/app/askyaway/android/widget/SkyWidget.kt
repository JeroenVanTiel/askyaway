package app.askyaway.android.widget

import android.content.Context
import android.content.Intent
import android.graphics.Paint
import android.graphics.Typeface
import android.util.TypedValue
import android.widget.RemoteViews
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.AndroidRemoteViews
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.currentState
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.appWidgetBackground
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.wrapContentHeight
import androidx.glance.layout.padding
import androidx.glance.layout.ContentScale
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import app.askyaway.android.MainActivity
import app.askyaway.android.PlaceFiles
import app.askyaway.android.R
import app.askyaway.android.catalogueOrNull
import app.askyaway.android.billing.Store
import app.askyaway.core.billing.PlaceLimit
import app.askyaway.android.moments.Moments
import app.askyaway.core.panel.clock
import app.askyaway.core.settings.AppSettings
import app.askyaway.core.sky.SkyScrim
import app.askyaway.core.sky.SkyShape
import app.askyaway.core.widget.WidgetContent
import app.askyaway.core.widget.WidgetModel
import app.askyaway.core.widget.WidgetPlace
import app.askyaway.sky.SkyArtAsset
import app.askyaway.sky.SkyPainter
import java.time.Instant
import java.time.ZoneId
import kotlin.math.roundToInt

/**
 * The home-screen widget (REQ-SKY-003), small and medium, per "UI example 5 · Widgets": name, city
 * and temperature over the place's sky, the big local time and, when wide, one status line. It only
 * reads what the app cached (NFR-006); SkyRefreshWorker redraws it every 15 minutes, and the clock is a
 * TextClock that ticks on its own. Each widget shows the person chosen for it in WidgetPlaceActivity,
 * or the first person; tapping it opens their day.
 */
class SkyWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(SMALL, TALL, MEDIUM))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        // Read during composition, so a redraw shows the current stores. Glance only recomposes a
        // running session when the widget's state changes, hence the REDRAWN stamp (see redrawAll).
        provideContent { Widget(content(context, currentState<Preferences>()[WidgetPlaces.KEY])) }
    }

    private fun content(context: Context, chosen: String?): WidgetContent {
        val files = PlaceFiles(context)
        val settings = AppSettings(context.filesDir).load()
        val places = files.store.places()
        val place = places.firstOrNull { it.id == chosen } ?: places.firstOrNull()
        // REQ-PLC-003: a place locked on free shows the lock state and opens the app (and its paywall).
        if (place != null && PlaceLimit.isLocked(place, places, Store.premium(context))) {
            val brand = context.catalogueOrNull("web.brand")?.replace(' ', '\u00A0') ?: ""
            val locked = context.catalogueOrNull("widget.locked", mapOf("app" to brand)) ?: ""
            return WidgetModel.content(
                place = null, file = null, now = Instant.now(), unit = settings.temperatureUnit, home = settings.homeCity,
                deviceZone = ZoneId.systemDefault(), lookup = { key, args -> context.catalogueOrNull(key, args) }, time = ::clock,
            ).copy(emptyText = locked, accessibilityLabel = locked)
        }
        return WidgetModel.content(
            place = place?.let { WidgetPlace(it.id, it.name, it.city) },
            file = place?.let { files.cache.load(it.city.id)?.place },
            now = Instant.now(), unit = settings.temperatureUnit, home = settings.homeCity, deviceZone = ZoneId.systemDefault(),
            lookup = { key, args -> context.catalogueOrNull(key, args) }, time = ::clock,
        )
    }

    companion object {
        val SMALL = DpSize(110.dp, 110.dp)
        /** Two cells wide, two or more high: room for the temperature under the clock. */
        val TALL = DpSize(110.dp, 180.dp)
        val MEDIUM = DpSize(250.dp, 110.dp)

        private val REDRAWN = longPreferencesKey("redrawn")

        /**
         * Redraws every widget from the current stores. update() alone is not enough: while a widget's
         * Glance session is still running it recomposes only on a state change, so a place file that
         * arrived seconds after the first draw stayed hidden until the session ended.
         */
        suspend fun redrawAll(context: Context) {
            val widget = SkyWidget()
            for (id in GlanceAppWidgetManager(context).getGlanceIds(SkyWidget::class.java)) {
                updateAppWidgetState(context, id) { it[REDRAWN] = System.currentTimeMillis() }
                widget.update(context, id)
            }
        }
    }
}

private val white = ColorProvider(Color.White)

@Composable
private fun Widget(content: WidgetContent) {
    val context = LocalContext.current
    val size = LocalSize.current
    val wide = size.width >= SkyWidget.MEDIUM.width
    val density = context.resources.displayMetrics.density
    // The sky as a still frame at the widget's own size, with the full card shade for the white text.
    val sky = SkyPainter(content.sky, SkyArtAsset.get(context), SkyShape.WIDE, content.land, content.seed, SkyScrim.CARD)
        .bitmap((size.width.value * density).roundToInt().coerceAtLeast(1), (size.height.value * density).roundToInt().coerceAtLeast(1))
    Box(
        GlanceModifier.fillMaxSize().appWidgetBackground().cornerRadius(16.dp)
            .clickable(actionStartActivity(open(context, content.place?.id)))
            .semantics { contentDescription = content.accessibilityLabel },
    ) {
        Image(ImageProvider(sky), contentDescription = null, modifier = GlanceModifier.fillMaxSize(), contentScale = ContentScale.Crop)
        val place = content.place
        if (place == null) {
            Box(GlanceModifier.fillMaxSize().padding(16.dp), contentAlignment = Alignment.BottomStart) {
                Text(
                    content.emptyText.orEmpty(), maxLines = 3,
                    style = TextStyle(color = white, fontSize = (if (wide) 17 else 15).sp, fontWeight = FontWeight.Medium),
                )
            }
            return@Box
        }
        // Small and tall: the temperature moves under the clock, so the name and city get the full width.
        val tall = !wide && size.height >= SkyWidget.TALL.height
        val temperature: @Composable () -> Unit = {
            content.temperature?.let { Text(it, maxLines = 1, style = TextStyle(color = white, fontSize = 20.sp)) }
        }
        Column(GlanceModifier.fillMaxSize().padding(16.dp)) {
            Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
                Column(GlanceModifier.defaultWeight()) {
                    Text(place.name, maxLines = 1, style = TextStyle(color = white, fontSize = 16.sp, fontWeight = FontWeight.Bold))
                    Text(place.city.name, maxLines = 1, style = TextStyle(color = white, fontSize = 13.sp))
                }
                if (!tall) temperature()
            }
            Spacer(GlanceModifier.height(if (wide) 4.dp else 6.dp))
            // wrapContentHeight: without it the clock's container takes the rest of the height.
            AndroidRemoteViews(
                clockViews(context, content.zone, clockSize(context, size.width.value - 32f, if (wide) 44f else 40f)),
                GlanceModifier.wrapContentHeight(),
            )
            if (tall) temperature()
            if (wide) {
                content.statusLine?.let {
                    Spacer(GlanceModifier.height(6.dp))
                    Text(it, maxLines = 1, style = TextStyle(color = white, fontSize = 15.sp, fontWeight = FontWeight.Medium))
                }
            }
        }
    }
}

/**
 * The clock's text size: [maxSp], or smaller so "00:00" fits [widthDp] in the clock's own font
 * (widget_clock.xml). A two-cell widget on a dense phone is only about 80 dp wide inside its padding.
 */
private fun clockSize(context: Context, widthDp: Float, maxSp: Float): Float {
    val paint = Paint().apply {
        typeface = Typeface.create("sans-serif-light", Typeface.NORMAL)
        fontFeatureSettings = "tnum"
        textSize = 100f
    }
    val perSp = paint.measureText("00:00") / 100f * context.resources.configuration.fontScale
    return minOf(maxSp, widthDp * 0.95f / perSp)
}

/** Opens the app, on the widget's person when there is one. */
private fun open(context: Context, placeId: String?): Intent =
    Intent(context, MainActivity::class.java)
        .setAction("widget.${placeId.orEmpty()}")
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        .apply { placeId?.let { putExtra(Moments.EXTRA_PLACE, it) } }

/** HH:mm in the place's zone, kept current by the system without redrawing the widget. */
private fun clockViews(context: Context, zone: String, sizeSp: Float) = RemoteViews(context.packageName, R.layout.widget_clock).apply {
    setString(R.id.widget_clock, "setTimeZone", zone)
    setTextViewTextSize(R.id.widget_clock, TypedValue.COMPLEX_UNIT_SP, sizeSp)
}

class SkyWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = SkyWidget()

    override fun onUpdate(context: Context, appWidgetManager: android.appwidget.AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        SkyRefreshWorker.schedule(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        SkyRefreshWorker.cancel(context)
    }
}
