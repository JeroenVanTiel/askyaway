package app.askyaway.android.ui.settings

import android.content.Intent
import android.net.Uri
import android.provider.Settings as SystemSettings
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.askyaway.android.catalogue
import app.askyaway.android.ui.Dimens
import app.askyaway.android.ui.LocalPalette
import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.places.Place
import app.askyaway.core.places.WakingWindow
import app.askyaway.core.settings.Settings

/** The moment types in place files; the local reminders get their switches when they are built. */
private const val PRIVACY_POLICY_URL = "https://askyaway.app/privacy"
private val tabular = TextStyle(fontFeatureSettings = "tnum")

/**
 * Settings (REQ-SET-001): home city, temperature unit, default waking hours and the loved ones list.
 * Per-type notifications (moments, important days, time-difference changes) with the "notifications are
 * off" line, and a call reminder per place.
 * Restore purchases, and Manage subscription while a subscription is owned (T098).
 */
@Composable
fun SettingsScreen(
    settings: Settings,
    places: List<Place>,
    onChange: ((Settings) -> Settings) -> Unit,
    onChangeHomeCity: () -> Unit,
    onRemove: (Place) -> Unit,
    notificationsOff: Boolean = false,
    onChangePlace: (Place) -> Unit = {},
    onRestore: () -> Unit = {},
    /** Opens Play's page for the owned subscription; null hides the row (no subscription). */
    onManageSubscription: (() -> Unit)? = null,
) {
    val context = LocalContext.current
    val p = LocalPalette.current
    var removing by remember { mutableStateOf<Place?>(null) }
    Column(
        Modifier.fillMaxSize().background(p.background).safeDrawingPadding().verticalScroll(rememberScrollState())
            .padding(horizontal = Dimens.gutter, vertical = 24.dp),
        verticalArrangement = Arrangement.spacedBy(24.dp),
    ) {
        Text(context.catalogue("set.title"), color = p.ink, fontSize = 34.sp, fontWeight = FontWeight.Bold, modifier = Modifier.semantics { heading() })

        Section {
            Row(context.catalogue("set.home_city"), settings.homeCity?.name ?: "", onClick = onChangeHomeCity)
        }

        Section(context.catalogue("set.temperature_unit")) {
            for ((unit, key) in listOf(TemperatureUnit.CELSIUS to "set.unit_celsius", TemperatureUnit.FAHRENHEIT to "set.unit_fahrenheit")) {
                val selected = settings.temperatureUnit == unit
                androidx.compose.foundation.layout.Row(
                    Modifier.fillMaxWidth().heightIn(min = 56.dp)
                        .selectable(selected, role = Role.RadioButton) { onChange { it.copy(temperatureUnit = unit) } }
                        .padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(context.catalogue(key), color = p.ink, fontSize = 17.sp, modifier = Modifier.weight(1f))
                    RadioButton(selected = selected, onClick = null)
                }
            }
        }

        Section(context.catalogue("set.default_waking_window")) {
            WakingWindowRows(settings.defaultWakingWindow) { w -> onChange { it.copy(defaultWakingWindow = w) } }
        }

        Section(context.catalogue("set.notifications")) {
            if (notificationsOff) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(context.catalogue("set.notifications_off"), color = p.ink, fontSize = 17.sp)
                    Text(
                        context.catalogue("set.open_settings"), color = p.accent, fontSize = 17.sp, fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.heightIn(min = 48.dp).clickable(role = Role.Button) {
                            context.startActivity(
                                Intent(SystemSettings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(SystemSettings.EXTRA_APP_PACKAGE, context.packageName),
                            )
                        }.padding(vertical = 12.dp),
                    )
                }
                HorizontalDivider(color = p.hairline)
            }
            Settings.NOTIFY_TYPES.forEachIndexed { i, type ->
                if (i > 0) HorizontalDivider(color = p.hairline)
                SwitchRow(context.catalogue("set.notify.$type"), settings.notifies(type), dimmed = notificationsOff) { new ->
                    onChange { s -> s.copy(notifyOff = if (new) s.notifyOff - type else s.notifyOff + type) }
                }
            }
        }
        // REQ-MOM-006: warnings and earthquakes are for information only.
        Text(context.catalogue("set.warnings_note"), color = p.inkSecondary, fontSize = 14.sp, modifier = Modifier.padding(horizontal = 4.dp))

        if (places.isNotEmpty()) {
            Section(context.catalogue("set.places")) {
                places.forEachIndexed { i, place ->
                    if (i > 0) HorizontalDivider(color = p.hairline)
                    Row(place.name, context.catalogue("set.place.delete"), onClick = { removing = place })
                    // REQ-DAY-006: one reminder when the call window opens, off by default.
                    SwitchRow(context.catalogue("set.awake_reminder", "name" to place.name), place.awakeReminder, dimmed = notificationsOff) { on ->
                        onChangePlace(place.copy(awakeReminder = on))
                    }
                }
            }
        }

        Section {
            Row(context.catalogue("set.restore_purchases"), "", onClick = onRestore)
            onManageSubscription?.let {
                HorizontalDivider(color = p.hairline)
                Row(context.catalogue("set.manage_subscription"), "", onClick = it)
            }
        }

        Section {
            Row(context.catalogue("set.privacy"), "", onClick = {
                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(PRIVACY_POLICY_URL)))
            })
        }
    }

    removing?.let { place ->
        AlertDialog(
            onDismissRequest = { removing = null },
            title = { Text(context.catalogue("set.place.delete_title", "name" to place.name)) },
            text = { Text(context.catalogue("set.place.delete_body", "name" to place.name)) },
            confirmButton = {
                TextButton(onClick = { onRemove(place); removing = null }) { Text(context.catalogue("set.place.delete")) }
            },
            dismissButton = { TextButton(onClick = { removing = null }) { Text(context.catalogue("set.cancel")) } },
        )
    }
}

@Composable
private fun Section(title: String? = null, content: @Composable () -> Unit) {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(Dimens.cardCorner)
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        title?.let { Text(it, color = p.inkSecondary, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.semantics { heading() }) }
        Column(Modifier.fillMaxWidth().clip(shape).background(p.surface).border(1.dp, p.hairline, shape)) { content() }
    }
}

@Composable
private fun SwitchRow(title: String, on: Boolean, dimmed: Boolean, onToggle: (Boolean) -> Unit) {
    val p = LocalPalette.current
    androidx.compose.foundation.layout.Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).toggleable(on, role = Role.Switch, onValueChange = onToggle).padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, color = if (dimmed) p.inkSecondary else p.ink, fontSize = 17.sp, modifier = Modifier.weight(1f))
        Switch(checked = on, onCheckedChange = null)
    }
}

@Composable
private fun Row(title: String, value: String, onClick: () -> Unit) {
    val p = LocalPalette.current
    androidx.compose.foundation.layout.Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).clickable(onClick = onClick).padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(title, color = p.ink, fontSize = 17.sp, modifier = Modifier.weight(1f))
        if (value.isNotEmpty()) Text(value, color = p.inkSecondary, fontSize = 17.sp)
    }
}

/** Start and end of the waking window, each opening a 24-hour time picker. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun WakingWindowRows(window: WakingWindow, onChange: (WakingWindow) -> Unit) {
    val p = LocalPalette.current
    val context = LocalContext.current
    var editing by remember { mutableStateOf<Boolean?>(null) } // true = start, false = end
    fun hhmm(minutes: Int) = "%02d:%02d".format((minutes / 60) % 24, minutes % 60)
    androidx.compose.foundation.layout.Row(
        Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(context.catalogue("set.waking_window"), color = p.ink, fontSize = 17.sp, modifier = Modifier.weight(1f))
        Text(hhmm(window.start), color = p.accent, fontSize = 17.sp, style = tabular, modifier = Modifier.clickable { editing = true }.padding(8.dp))
        Text("–", color = p.inkSecondary, fontSize = 17.sp)
        Text(hhmm(window.end), color = p.accent, fontSize = 17.sp, style = tabular, modifier = Modifier.clickable { editing = false }.padding(8.dp))
    }
    editing?.let { isStart ->
        val current = if (isStart) window.start else window.end
        val state = rememberTimePickerState(initialHour = (current / 60) % 24, initialMinute = current % 60, is24Hour = true)
        AlertDialog(
            onDismissRequest = { editing = null },
            text = { TimePicker(state) },
            confirmButton = {
                TextButton(onClick = {
                    val m = state.hour * 60 + state.minute
                    onChange(if (isStart) window.copy(start = m) else window.copy(end = m))
                    editing = null
                }) { Text(stringResource(android.R.string.ok)) }
            },
            dismissButton = { TextButton(onClick = { editing = null }) { Text(context.catalogue("set.cancel")) } },
        )
    }
}
