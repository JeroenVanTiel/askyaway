package app.askyaway.android.ui.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.askyaway.android.catalogue
import app.askyaway.android.ui.Dimens
import app.askyaway.android.ui.LocalPalette

/** Widget explainer after the first place (REQ-ONB-002), with "Later". No permission is asked. */
@Composable
fun WidgetPrompt(onLater: () -> Unit) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val app = context.catalogue("web.brand")
    Column(
        Modifier.fillMaxSize().background(p.background).safeDrawingPadding().padding(horizontal = Dimens.gutter, vertical = 24.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        Spacer(Modifier.weight(1f))
        Text(context.catalogue("onb.widget_title"), color = p.ink, fontSize = 34.sp, fontWeight = FontWeight.Bold, modifier = Modifier.semantics { heading() })
        Text(context.catalogue("onb.widget_body", "app" to app), color = p.inkSecondary, fontSize = 20.sp)
        Spacer(Modifier.weight(1f))
        Box(
            Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(RoundedCornerShape(22.dp)).background(p.accent).clickable(onClick = onLater),
            contentAlignment = Alignment.Center,
        ) { Text(context.catalogue("onb.widget_later"), color = p.onAccent, fontSize = 20.sp, fontWeight = FontWeight.SemiBold) }
    }
}
