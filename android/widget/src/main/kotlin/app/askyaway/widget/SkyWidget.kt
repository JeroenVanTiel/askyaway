package app.askyaway.widget

import android.content.Context
import androidx.compose.ui.graphics.Color
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Box
import androidx.glance.layout.fillMaxSize
import app.askyaway.core.places.PlaceStore
import app.askyaway.core.sky.SkyInputs
import app.askyaway.core.sky.computeSky
import app.askyaway.core.sky.formatISO8601Seconds

/** S13 shell: the first place's clear-sky colour. Weather, time and name come in S14. */
class SkyWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val place = PlaceStore(context.filesDir).places().firstOrNull()
        val colour = place?.let {
            val sky = computeSky(
                SkyInputs(
                    lat = it.city.lat, lon = it.city.lon,
                    timeUtc = formatISO8601Seconds((System.currentTimeMillis() / 1000 * 1000).toDouble()),
                    cloudCover = 0.0, precipMm = 0.0, snowfallCm = 0.0, wmoCode = 0,
                ),
            )
            Color(0xFF000000 or sky.gradient[1].substring(1).toLong(16))
        } ?: Color.DarkGray
        provideContent { Box(GlanceModifier.fillMaxSize().background(colour)) {} }
    }
}

class SkyWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = SkyWidget()
}
