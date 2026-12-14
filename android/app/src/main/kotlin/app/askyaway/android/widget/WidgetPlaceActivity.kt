package app.askyaway.android.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.state.getAppWidgetState
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.lifecycle.lifecycleScope
import app.askyaway.android.PlaceFiles
import app.askyaway.android.catalogue
import app.askyaway.android.ui.AppTheme
import app.askyaway.android.ui.Dimens
import app.askyaway.android.ui.LocalPalette
import kotlinx.coroutines.launch

/**
 * Which person a widget shows (REQ-SKY-003). On Android 12 and later the widget is added showing the
 * first person and this screen opens from "Widget settings"; on older versions it opens when the
 * widget is added. The choice is kept per widget on the device.
 */
class WidgetPlaceActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val widgetId = intent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return finish()
        val result = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        setResult(RESULT_CANCELED, result)
        val places = PlaceFiles(this).store.places()

        setContent {
            val chosen by produceState<String?>(null) { value = WidgetPlaces.placeId(this@WidgetPlaceActivity, widgetId) }
            AppTheme {
                val p = LocalPalette.current
                Column(
                    Modifier.fillMaxSize().background(p.background).safeDrawingPadding().verticalScroll(rememberScrollState())
                        .padding(horizontal = Dimens.gutter, vertical = 24.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Text(catalogue("widget.place_label"), color = p.ink, fontSize = 28.sp, fontWeight = FontWeight.Bold, modifier = Modifier.semantics { heading() })
                    if (places.isEmpty()) Text(catalogue("widget.empty"), color = p.inkSecondary, fontSize = 17.sp)
                    Column {
                        places.forEachIndexed { i, place ->
                            if (i > 0) HorizontalDivider(color = p.hairline)
                            val selected = place.id == (chosen ?: places.first().id)
                            androidx.compose.foundation.layout.Row(
                                Modifier.fillMaxWidth().heightIn(min = 56.dp)
                                    .selectable(selected, role = Role.RadioButton) {
                                        lifecycleScope.launch {
                                            WidgetPlaces.choose(this@WidgetPlaceActivity, widgetId, place.id)
                                            setResult(RESULT_OK, result)
                                            finish()
                                        }
                                    }
                                    .padding(horizontal = 4.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(Modifier.weight(1f)) {
                                    Text(place.name, color = p.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                                    Text(place.city.name, color = p.inkSecondary, fontSize = 15.sp)
                                }
                                RadioButton(selected = selected, onClick = null)
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * The person chosen per widget, in the widget's own Glance state (removed with the widget). A widget
 * without a choice, or whose person was removed, shows the first person.
 */
object WidgetPlaces {
    val KEY = stringPreferencesKey("place_id")

    suspend fun placeId(context: Context, widgetId: Int): String? =
        getAppWidgetState(context, PreferencesGlanceStateDefinition, GlanceAppWidgetManager(context).getGlanceIdBy(widgetId))[KEY]

    suspend fun choose(context: Context, widgetId: Int, placeId: String) {
        val glanceId = GlanceAppWidgetManager(context).getGlanceIdBy(widgetId)
        updateAppWidgetState(context, glanceId) { it[KEY] = placeId }
        SkyWidget().update(context, glanceId)
    }
}
