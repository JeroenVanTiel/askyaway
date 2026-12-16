package app.askyaway.android.ui.paywall

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.askyaway.android.billing.PayOption
import app.askyaway.android.catalogue
import app.askyaway.android.catalogueOrNull
import app.askyaway.android.ui.Dimens
import app.askyaway.android.ui.LocalPalette
import app.askyaway.core.billing.Products

private const val PRIVACY_POLICY_URL = "https://askyaway.app/privacy"

/**
 * Paywall (REQ-PAY-001), parity with iOS PaywallScreen: yearly first and selected, then monthly and
 * lifetime, the trial lines while yearly has a trial, the renewal terms, the privacy link and
 * "Restore purchases". Shown only when the user tries a premium action.
 */
@Composable
fun PaywallScreen(
    options: List<PayOption>,
    busy: Boolean,
    onBuy: (PayOption) -> Unit,
    onRestore: () -> Unit,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val p = LocalPalette.current
    var selected by rememberSaveable { mutableStateOf(Products.YEARLY) }
    val chosen = options.firstOrNull { it.productId == selected } ?: options.firstOrNull()
    val shape = RoundedCornerShape(Dimens.cardCorner)
    Column(
        Modifier.fillMaxSize().background(p.background).safeDrawingPadding().verticalScroll(rememberScrollState())
            .padding(horizontal = Dimens.gutter, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.CenterEnd) {
            // A text-free close mark; TalkBack reads "Not now".
            Text(
                "✕", color = p.ink, fontSize = 22.sp,
                modifier = Modifier.heightIn(min = 48.dp).clickable(onClick = onClose)
                    .semantics { contentDescription = context.catalogueOrNull("card.not_now") ?: context.catalogue("onb.widget_later") }
                    .padding(12.dp),
            )
        }
        Text(context.catalogue("pay.title"), color = p.ink, fontSize = 30.sp, fontWeight = FontWeight.Bold, modifier = Modifier.semantics { heading() })
        Text(context.catalogue("pay.body"), color = p.inkSecondary, fontSize = 20.sp)
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            for (option in options) {
                val on = option.productId == chosen?.productId
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(shape).background(p.surface)
                        .border(if (on) 2.5.dp else 1.dp, if (on) p.accent else p.hairline, shape)
                        .selectable(on, role = Role.RadioButton) { selected = option.productId }
                        .padding(16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(name(context, option.productId), color = p.ink, fontSize = 20.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    Text(priceLine(context, option), color = p.inkSecondary, fontSize = 17.sp, style = TextStyle(fontFeatureSettings = "tnum"))
                }
            }
        }
        val trial = chosen?.takeIf { it.productId == Products.YEARLY }?.trialDays?.let { days ->
            context.catalogueOrNull("pay.trial", mapOf("days" to "$days", "price" to chosen.price))
        }
        if (trial != null) {
            Column(Modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(trial, color = p.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
                context.catalogueOrNull("pay.trial_note_play")?.let { Text(it, color = p.inkSecondary, fontSize = 14.sp) }
            }
        }
        val enabled = !busy && chosen != null
        Box(
            Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(shape)
                .background(if (enabled) p.accent else p.accent.copy(alpha = 0.4f))
                .clickable(enabled = enabled, role = Role.Button) { chosen?.let(onBuy) },
            contentAlignment = Alignment.Center,
        ) {
            Text(context.catalogue("pay.cta"), color = p.onAccent, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
        }
        context.catalogueOrNull("pay.terms_play")?.let { Text(it, color = p.inkSecondary, fontSize = 14.sp) }
        // Google Play has no standard EULA like Apple's: only the privacy policy until the owner's terms exist.
        Text(
            context.catalogue("set.privacy"), color = p.ink, fontSize = 14.sp, fontWeight = FontWeight.Medium,
            textDecoration = TextDecoration.Underline,
            modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp)
                .clickable { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(PRIVACY_POLICY_URL))) }
                .padding(vertical = 14.dp),
        )
        Box(
            Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(enabled = !busy, role = Role.Button, onClick = onRestore),
            contentAlignment = Alignment.Center,
        ) {
            Text(context.catalogue("pay.restore"), color = p.ink, fontSize = 17.sp, fontWeight = FontWeight.Medium)
        }
    }
}

private fun name(context: android.content.Context, id: String) = context.catalogue(
    when (id) {
        Products.YEARLY -> "pay.yearly"
        Products.MONTHLY -> "pay.monthly"
        else -> "pay.lifetime"
    },
)

private fun priceLine(context: android.content.Context, option: PayOption): String {
    val key = when (option.productId) {
        Products.YEARLY -> "pay.per_year"
        Products.MONTHLY -> "pay.per_month"
        else -> "pay.once"
    }
    return context.catalogueOrNull(key, mapOf("price" to option.price)) ?: option.price
}
