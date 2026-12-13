package app.askyaway.android.ui.skycard

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.askyaway.android.catalogue
import app.askyaway.android.catalogueOrNull
import app.askyaway.android.ui.Dimens
import app.askyaway.android.ui.LocalPalette
import app.askyaway.core.moments.SkyCardModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * "A moment" (REQ-MOM-005, UI example 4): headline, detail, the card, an editable one-line message and
 * the system share sheet. The headline uses the display name on this screen only.
 */
@Composable
fun SkyCardScreen(model: SkyCardModel, onClose: () -> Unit) {
    val context = LocalContext.current
    val p = LocalPalette.current
    var message by rememberSaveable { mutableStateOf(model.defaultLine) }
    val picture by produceState<android.graphics.Bitmap?>(null, model, message) {
        value = withContext(Dispatchers.Default) { SkyCardImage.render(context, model, message) }
    }
    Column(
        Modifier.fillMaxSize().background(p.background).safeDrawingPadding().verticalScroll(rememberScrollState())
            .padding(horizontal = Dimens.gutter, vertical = 24.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (model.isMoment) context.catalogueOrNull("card.eyebrow")?.let { Text(it, color = p.inkSecondary, fontSize = 16.sp) }
            Spacer(Modifier.weight(1f))
            val close = context.catalogueOrNull("card.not_now") ?: context.catalogue("onb.widget_later")
            Box(
                Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp).clickable(role = Role.Button, onClick = onClose),
                contentAlignment = Alignment.Center,
            ) { Text(close, color = p.ink, fontSize = 20.sp, fontWeight = FontWeight.Medium) }
        }
        if (model.headline.isNotEmpty()) {
            Text(model.headline, color = p.ink, fontSize = 34.sp, fontWeight = FontWeight.Bold, lineHeight = 40.sp, modifier = Modifier.semantics { heading() })
        }
        model.detail?.let { Text(it, color = p.inkSecondary, fontSize = 20.sp) }
        val description = model.imageTexts(message.trim()).joinToString(", ")
        picture?.let { bitmap ->
            Image(
                bitmap.asImageBitmap(), contentDescription = description, contentScale = ContentScale.FillWidth,
                modifier = Modifier.fillMaxWidth(),
            )
        }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            val label = context.catalogueOrNull("card.line_label")
            label?.let { Text(it, color = p.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold) }
            OutlinedTextField(
                value = message,
                onValueChange = { message = it.replace('\n', ' ').take(SkyCardModel.MAX_LINE) },
                singleLine = true,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                shape = RoundedCornerShape(16.dp),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = p.accent, unfocusedBorderColor = p.outline,
                    focusedContainerColor = p.surface, unfocusedContainerColor = p.surface,
                    focusedTextColor = p.ink, unfocusedTextColor = p.ink,
                ),
                textStyle = TextStyle(fontSize = 20.sp),
                modifier = Modifier.fillMaxWidth().semantics { label?.let { contentDescription = it } },
            )
        }
        val send = context.catalogue("card.send")
        Box(
            Modifier.fillMaxWidth().heightIn(min = 56.dp).background(p.accent, RoundedCornerShape(16.dp))
                .clickable(role = Role.Button) { SkyCardImage.share(context, model, message) },
            contentAlignment = Alignment.Center,
        ) { Text(send, color = p.onAccent, fontSize = 20.sp, fontWeight = FontWeight.SemiBold) }
        context.catalogueOrNull("card.send_note")?.let {
            Text(it, color = p.inkSecondary, fontSize = 14.sp, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
        }
    }
}
