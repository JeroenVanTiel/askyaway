package app.askyaway.android.ui.day

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.askyaway.android.parseHex
import app.askyaway.android.ui.Dimens
import app.askyaway.android.ui.LocalPalette
import app.askyaway.core.day.DaylightBand
import app.askyaway.core.day.TheirDayModel

private val tabular = TextStyle(fontFeatureSettings = "tnum")

/**
 * Their day (UI example 3): the place's sky card, the next 24 hours as a daylight band over your
 * shared waking hours, four forecast tiles and the coming-up list. Renders from cache.
 */
@Composable
fun TheirDayScreen(day: TheirDayModel, next24Title: String?) {
    val p = LocalPalette.current
    Column(
        Modifier.fillMaxSize().background(p.background).safeDrawingPadding().verticalScroll(rememberScrollState())
            .padding(horizontal = Dimens.gutter, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(24.dp),
    ) {
        Header(day)
        next24Title?.let { Text(it, color = p.ink, fontSize = 22.sp, fontWeight = FontWeight.Bold, modifier = Modifier.semantics { heading() }) }
        DaylightCard(day)
        // A time sequence: left to right in every locale.
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) { Tiles(day.tiles) }
        if (day.comingUp.isNotEmpty()) ComingUp(day.comingUpTitle, day.comingUp)
    }
}

@Composable
private fun Header(day: TheirDayModel) {
    val p = LocalPalette.current
    val shadow = Shadow(p.skyTextShadow, blurRadius = 12f)
    Box(
        Modifier.fillMaxWidth().aspectRatio(1.5f).clip(RoundedCornerShape(Dimens.panelCorner))
            .background(Brush.verticalGradient(day.sky.gradient.map(::parseHex)))
            .clearAndSetSemantics { contentDescription = day.headerAccessibilityLabel; heading() },
    ) {
        Column(Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 20.dp)) {
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(Modifier.weight(1f)) {
                    Text(day.name, color = p.onSky, fontSize = 28.sp, fontWeight = FontWeight.Bold, maxLines = 2, style = TextStyle(shadow = shadow))
                    Text(day.cityLine, color = p.onSky, fontSize = 17.sp, maxLines = 2, style = TextStyle(shadow = shadow))
                }
                Text(day.time, color = p.onSky, fontSize = 64.sp, maxLines = 1, style = tabular.copy(shadow = shadow))
            }
            Spacer(Modifier.weight(1f))
            Text(day.bottomLine, color = p.onSky, fontSize = 17.sp, style = TextStyle(shadow = shadow))
        }
    }
}

@Composable
private fun DaylightCard(day: TheirDayModel) {
    val p = LocalPalette.current
    val shape = RoundedCornerShape(Dimens.cardCorner)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(p.surface).border(1.dp, p.hairline, shape).padding(horizontal = 16.dp, vertical = 20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            TickLabels(day.ticks.map { it.fraction to it.placeLabel })
            DaylightBar(day.band)
        }
        if (day.theirTimeCaption != null) {
            Caption(day.theirTimeCaption!!)
        } else if (day.sunrise != null || day.sunset != null) {
            Caption(listOfNotNull(day.sunrise?.let { "↑ $it" }, day.sunset?.let { "↓ $it" }).joinToString("   "))
        }
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            CallWindowBar(day.callWindowSpan, Modifier.padding(top = 8.dp))
            TickLabels(day.ticks.map { it.fraction to it.homeLabel })
        }
        day.yourTimeCaption?.let { Caption(it) }
        when (val line = day.callLine) {
            is TheirDayModel.CallLine.Sentence -> Strong(line.text)
            is TheirDayModel.CallLine.Titled -> Column(Modifier.semantics(mergeDescendants = true) {}) {
                Strong(line.title)
                Strong(line.detail)
            }
            TheirDayModel.CallLine.None -> Unit
        }
        day.offsetLine?.let { Text(it, color = p.ink, fontSize = 15.sp) }
    }
}

@Composable
private fun Caption(text: String) {
    Text(text, color = LocalPalette.current.inkSecondary, fontSize = 13.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
}

@Composable
private fun Strong(text: String) {
    Text(text, color = LocalPalette.current.ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, style = tabular)
}

/** Times placed along the bar; hidden from TalkBack (the same times are in the sentences). */
@Composable
private fun TickLabels(ticks: List<Pair<Double, String>>) {
    val p = LocalPalette.current
    BoxWithConstraints(Modifier.fillMaxWidth().height(22.dp).clearAndSetSemantics {}) {
        val width = maxWidth
        for ((fraction, label) in ticks) {
            val x = (width * fraction.toFloat()).coerceIn(24.dp, width - 24.dp)
            Text(label, color = p.inkSecondary, fontSize = 15.sp, style = tabular, maxLines = 1, modifier = Modifier.offset(x = x - 22.dp))
        }
    }
}

/** Night and day segments with soft twilight edges at sunrise and sunset. */
@Composable
private fun DaylightBar(band: DaylightBand) {
    val p = LocalPalette.current
    val edge = 0.02f
    val stops = buildList {
        band.segments.forEachIndexed { i, s ->
            val a = band.fraction(s.start).toFloat()
            val b = band.fraction(s.end).toFloat()
            val colour = if (s.isDay) p.bandDay else p.bandNight
            add((if (i == 0) a else minOf(b, a + edge)) to colour)
            add((if (i == band.segments.lastIndex) b else maxOf(a, b - edge)) to colour)
            if (i < band.segments.lastIndex) add(b to p.bandTwilight)
        }
    }.toTypedArray()
    Canvas(Modifier.fillMaxWidth().height(36.dp).clearAndSetSemantics {}) {
        drawRoundRect(Brush.horizontalGradient(*stops), cornerRadius = CornerRadius(size.height / 2))
    }
}

/** Your 24 hours with the shared waking hours highlighted. */
@Composable
private fun CallWindowBar(span: ClosedFloatingPointRange<Double>?, modifier: Modifier) {
    val p = LocalPalette.current
    Canvas(modifier.fillMaxWidth().height(36.dp).clearAndSetSemantics {}) {
        val r = CornerRadius(size.height / 2)
        drawRoundRect(p.track, cornerRadius = r)
        if (span != null) {
            val x = (span.start * size.width).toFloat()
            val w = maxOf(size.height, ((span.endInclusive - span.start) * size.width).toFloat())
            drawRoundRect(p.accent, topLeft = Offset(x, 0f), size = Size(w, size.height), cornerRadius = r)
        }
    }
}

@Composable
private fun Tiles(tiles: List<TheirDayModel.Tile>) {
    val p = LocalPalette.current
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        for (tile in tiles) {
            val shape = RoundedCornerShape(18.dp)
            Column(
                Modifier.weight(1f).clip(shape).background(p.surface).border(1.dp, p.hairline, shape).padding(vertical = 14.dp)
                    .clearAndSetSemantics { contentDescription = tile.accessibilityLabel },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(tile.time, color = p.inkSecondary, fontSize = 15.sp, style = tabular, maxLines = 1)
                Box(Modifier.size(44.dp).clip(CircleShape).background(Brush.verticalGradient(tile.sky.gradient.map(::parseHex))))
                tile.temperature?.let { Text(it, color = p.ink, fontSize = 20.sp, fontWeight = FontWeight.SemiBold, style = tabular, maxLines = 1) }
            }
        }
    }
}

@Composable
private fun ComingUp(title: String, rows: List<TheirDayModel.DayRow>) {
    val p = LocalPalette.current
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(title, color = p.ink, fontSize = 22.sp, fontWeight = FontWeight.Bold, modifier = Modifier.semantics { heading() })
        for (row in rows) {
            Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(row.dayLabel, color = p.inkSecondary, fontSize = 15.sp, style = tabular)
                Column {
                    Text(row.name, color = p.ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                    row.kind?.let { Text(it, color = p.inkSecondary, fontSize = 13.sp) }
                }
            }
        }
    }
}

