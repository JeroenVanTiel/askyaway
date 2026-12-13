package app.askyaway.android.ui.main

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.askyaway.android.catalogueOrNull
import app.askyaway.android.parseHex
import app.askyaway.android.ui.Dimens
import app.askyaway.android.ui.LocalPalette
import app.askyaway.core.day.CallBadge
import app.askyaway.core.panel.SkyPanelModel
import app.askyaway.android.ui.SkyCanvas
import app.askyaway.core.sky.SkyScrim
import app.askyaway.core.sky.SkyShape

private val tabular = TextStyle(fontFeatureSettings = "tnum")

/**
 * One place on the main screen (UI example 2): a wide sky with the big local time and the
 * temperature over it, then name and city, the status line and the call badge. The whole panel is
 * one TalkBack element: "Name, City, HH:mm, N degrees, summary", with the badge as its state (NFR-005).
 */
@Composable
fun SkyPanel(model: SkyPanelModel, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val context = LocalContext.current
    val badgeText = model.badge.stringKey?.let { context.catalogueOrNull(it) } ?: ""
    // At large font scales the badge moves below the text so the text keeps the full width.
    val stacked = LocalDensity.current.fontScale >= 1.3f
    Column(
        modifier
            .clickable(onClick = onClick)
            .clearAndSetSemantics {
                contentDescription = model.accessibilityLabel
                stateDescription = badgeText
                role = Role.Button
            },
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        SkyBlock(model)
        if (stacked) {
            TextColumn(model, Modifier.fillMaxWidth())
            Badge(model.badge)
        } else {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                TextColumn(model, Modifier.weight(1f))
                Badge(model.badge)
            }
        }
    }
}

@Composable
private fun SkyBlock(model: SkyPanelModel) {
    val p = LocalPalette.current
    val shadow = Shadow(p.skyTextShadow, blurRadius = 12f)
    Box(
        Modifier
            .fillMaxWidth()
            .aspectRatio(2f, matchHeightConstraintsFirst = false)
            .clip(RoundedCornerShape(Dimens.panelCorner)),
    ) {
        SkyCanvas(model.sky, Modifier.matchParentSize(), SkyShape.WIDE, model.land, model.seed, SkyScrim.TOP)
        Row(Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, top = 12.dp, bottom = 24.dp)) {
            Text(
                model.time, color = p.onSky, fontSize = 48.sp, maxLines = 1,
                style = tabular.copy(shadow = shadow), modifier = Modifier.weight(1f),
            )
            model.temperature?.let {
                Text(it, color = p.onSky, fontSize = 30.sp, maxLines = 1, style = tabular.copy(shadow = shadow), modifier = Modifier.padding(top = 6.dp))
            }
        }
    }
}

@Composable
private fun TextColumn(model: SkyPanelModel, modifier: Modifier) {
    val p = LocalPalette.current
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(
            buildAnnotatedString {
                withStyle(SpanStyle(color = p.ink, fontWeight = FontWeight.SemiBold)) { append(model.name) }
                append(" ")
                withStyle(SpanStyle(color = p.inkSecondary)) { append(model.city) }
            },
            fontSize = 20.sp, maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
        if (model.summary.isNotEmpty()) {
            Text(model.summary, color = p.inkSecondary, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        model.staleLabel?.let { Text(it, color = p.inkSecondary, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis) }
    }
}

/** "Good time to call" (filled), "Early there" / "Late there" (outlined), REQ-DAY-003. */
@Composable
fun Badge(badge: CallBadge) {
    val key = badge.stringKey ?: return
    val text = LocalContext.current.catalogueOrNull(key) ?: return
    val p = LocalPalette.current
    val good = badge == CallBadge.GOOD_TIME
    val shape = RoundedCornerShape(50)
    Text(
        text,
        color = if (good) p.onAccent else p.inkSecondary,
        fontSize = 15.sp,
        fontWeight = if (good) FontWeight.SemiBold else FontWeight.Medium,
        modifier = Modifier
            .clip(shape)
            .then(if (good) Modifier.background(p.accent) else Modifier.border(1.5.dp, p.outline, shape))
            .padding(horizontal = 12.dp, vertical = 8.dp),
    )
}
