package app.askyaway.android.ui.main

import android.icu.text.MeasureFormat
import android.icu.util.Measure
import android.icu.util.MeasureUnit
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.askyaway.android.catalogue
import app.askyaway.android.catalogueOrNull
import app.askyaway.android.ui.Dimens
import app.askyaway.android.ui.LocalPalette
import app.askyaway.core.panel.SkyPanelModel
import app.askyaway.core.panel.TemperatureUnit
import app.askyaway.core.panel.clock
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.coroutines.delay

/**
 * "Everyone" (UI example 2, REQ-SKY-002): the home date and time, one sky panel per place and the
 * add button. Renders from the cached place files; the clock ticks every minute.
 */
@Composable
fun MainScreen(
    panels: (Instant) -> List<SkyPanelModel>,
    home: ZoneId,
    onOpen: (String) -> Unit,
    onSettings: () -> Unit,
    onAdd: () -> Unit,
    fixedNow: Instant? = null,
    /** Places locked on free (REQ-PLC-003): shown with the lock; the tap still goes to [onOpen]. */
    locked: Set<String> = emptySet(),
) {
    var now by remember { mutableStateOf(fixedNow ?: Instant.now()) }
    if (fixedNow == null) {
        LaunchedEffect(Unit) {
            while (true) {
                delay(60_000 - System.currentTimeMillis() % 60_000)
                now = Instant.now()
            }
        }
    }
    val p = LocalPalette.current
    LazyColumn(
        Modifier.fillMaxSize().background(p.background).safeDrawingPadding(),
        contentPadding = PaddingValues(start = Dimens.gutter, end = Dimens.gutter, bottom = 32.dp),
        verticalArrangement = Arrangement.spacedBy(28.dp),
    ) {
        item { MainHeader(now, home, onSettings) }
        items(panels(now), key = { it.id }) {
            Box {
                SkyPanel(it, onClick = { onOpen(it.id) })
                if (it.id in locked) LockedOverlay(Modifier.matchParentSize()) { onOpen(it.id) }
            }
        }
        item { AddSomeoneButton(onAdd) }
    }
}

@Composable
private fun MainHeader(now: Instant, home: ZoneId, onSettings: () -> Unit) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val locale = Locale.getDefault()
    Column(Modifier.padding(top = 24.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                context.catalogue("web.brand"), color = p.ink, fontSize = 34.sp, fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f).semantics { heading() },
            )
            // A text-free gear until an icon set is chosen; TalkBack reads "Settings".
            Text(
                "⚙", color = p.ink, fontSize = 24.sp,
                modifier = Modifier
                    .heightIn(min = 48.dp)
                    .clickable(onClick = onSettings)
                    .semantics { contentDescription = context.catalogue("set.title") }
                    .padding(12.dp),
            )
        }
        Text(longDate(now, home, locale), color = p.inkSecondary, fontSize = 17.sp)
        context.catalogueOrNull("main.where_you_are", mapOf("time" to clock(now, home)))?.let {
            Text(it, color = p.inkSecondary, fontSize = 17.sp, style = TextStyle(fontFeatureSettings = "tnum"))
        }
    }
}

/** Lock state over a place that is not live on free; the place is kept, a tap opens the paywall. */
@Composable
private fun LockedOverlay(modifier: Modifier, onClick: () -> Unit) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val label = context.catalogueOrNull("main.locked") ?: context.catalogue("widget.locked")
    Box(
        modifier.clip(RoundedCornerShape(Dimens.panelCorner)).background(p.background.copy(alpha = 0.72f))
            .clickable(onClick = onClick)
            .clearAndSetSemantics { contentDescription = label; role = Role.Button },
        contentAlignment = Alignment.Center,
    ) {
        Text(
            "🔒  $label", color = p.ink, fontSize = 20.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.clip(RoundedCornerShape(50)).background(p.surface).padding(horizontal = 18.dp, vertical = 10.dp),
        )
    }
}

/** Outlined full-width "+ Add someone" button. */
@Composable
private fun AddSomeoneButton(onAdd: () -> Unit) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val shape = RoundedCornerShape(Dimens.cardCorner)
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clip(shape)
            .border(1.5.dp, p.outline, shape)
            .clickable(onClick = onAdd),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text("+  " + context.catalogue("main.add_someone"), color = p.ink, fontSize = 20.sp, fontWeight = FontWeight.Medium)
    }
}

/** "Sunday 29 November" in home time and the system language. */
fun longDate(now: Instant, zone: ZoneId, locale: Locale): String =
    DateTimeFormatter.ofPattern("EEEE d MMMM", locale).format(now.atZone(zone))

/** "27 degrees Celsius" for TalkBack, in the user's unit and language. */
fun spokenTemperature(degrees: Int, unit: TemperatureUnit, locale: Locale = Locale.getDefault()): String =
    MeasureFormat.getInstance(locale, MeasureFormat.FormatWidth.WIDE).format(
        Measure(degrees, if (unit == TemperatureUnit.CELSIUS) MeasureUnit.CELSIUS else MeasureUnit.FAHRENHEIT),
    )
