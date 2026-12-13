package app.askyaway.android.ui.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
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
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.askyaway.android.CityIndex
import app.askyaway.android.catalogue
import app.askyaway.android.catalogueOrNull
import app.askyaway.android.parseHex
import app.askyaway.android.ui.Dimens
import app.askyaway.android.ui.LocalPalette
import app.askyaway.core.citysearch.CityResult
import app.askyaway.core.citysearch.CitySearch
import app.askyaway.core.panel.clock
import app.askyaway.core.placefile.PlaceSky
import app.askyaway.core.places.PlaceCity
import java.time.Instant
import java.time.ZoneId
import java.util.Locale
import app.askyaway.android.ui.SkyCanvas
import app.askyaway.core.sky.SkyScrim
import app.askyaway.core.sky.SkyShape

private val tabular = TextStyle(fontFeatureSettings = "tnum")

/**
 * "Who do you miss?" (UI example 1, REQ-ONB-001, REQ-PLC-001): a name, an on-device city search
 * with local times, a preview of the chosen city's sky, and one button "Show their sky". No account
 * and no permission prompt. Used for the first run and for adding someone later.
 */
@Composable
fun PlaceForm(onLoaded: (CitySearch) -> Unit, onAdd: (name: String, city: PlaceCity) -> Unit) {
    val context = LocalContext.current
    val p = LocalPalette.current
    var search by remember { mutableStateOf<CitySearch?>(null) }
    var name by remember { mutableStateOf("") }
    var query by remember { mutableStateOf("") }
    var selected by remember { mutableStateOf<CityResult?>(null) }
    LaunchedEffect(Unit) { CityIndex.load(context).also { search = it; onLoaded(it) } }
    val results = if (selected == null) search?.search(query, limit = 5).orEmpty() else emptyList()
    val now = Instant.now()

    Column(Modifier.fillMaxSize().background(p.background).safeDrawingPadding().imePadding()) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = Dimens.gutter, vertical = 24.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            Text(context.catalogue("web.brand"), color = p.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            Text(context.catalogue("onb.title"), color = p.ink, fontSize = 34.sp, fontWeight = FontWeight.Bold, modifier = Modifier.semantics { heading() })
            Field(context.catalogue("onb.name_label"), name, { name = it }, context.catalogue("onb.name_placeholder"), KeyboardCapitalization.Words)
            context.catalogueOrNull("onb.name_hint")?.let { Text(it, color = p.inkSecondary, fontSize = 15.sp) }
            Field(context.catalogue("onb.city_label"), query, { query = it; selected = null }, context.catalogue("onb.city_placeholder"), KeyboardCapitalization.Words)
            if (results.isNotEmpty()) Results(results, query, now) { selected = it; query = it.name }
            selected?.let { Preview(PlaceCity.from(it), now) }
        }
        if (results.isEmpty()) {
            Column(Modifier.padding(horizontal = Dimens.gutter, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                val city = selected
                val enabled = name.isNotBlank() && city != null
                Box(
                    Modifier.fillMaxWidth().heightIn(min = 56.dp).clip(RoundedCornerShape(22.dp))
                        .background(p.accent.copy(alpha = if (enabled) 1f else 0.4f))
                        .clickable(enabled = enabled) { if (city != null) onAdd(name.trim(), PlaceCity.from(city)) },
                    contentAlignment = Alignment.Center,
                ) { Text(context.catalogue("onb.cta"), color = p.onAccent, fontSize = 20.sp, fontWeight = FontWeight.SemiBold) }
                context.catalogueOrNull("onb.privacy_note")?.let {
                    Text(it, color = p.inkSecondary, fontSize = 15.sp, modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center)
                }
            }
        }
    }
}

@Composable
internal fun Field(label: String, value: String, onChange: (String) -> Unit, placeholder: String, caps: KeyboardCapitalization) {
    val p = LocalPalette.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(label, color = p.ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
        OutlinedTextField(
            value = value, onValueChange = onChange, singleLine = true,
            placeholder = { Text(placeholder) },
            keyboardOptions = KeyboardOptions(capitalization = caps, autoCorrectEnabled = false),
            shape = RoundedCornerShape(20.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedBorderColor = p.accent, unfocusedBorderColor = p.outline,
                focusedContainerColor = p.surface, unfocusedContainerColor = p.surface,
                focusedTextColor = p.ink, unfocusedTextColor = p.ink,
            ),
            textStyle = TextStyle(fontSize = 20.sp),
            modifier = Modifier.fillMaxWidth(),
        )
    }
}

/** City (typed part in bold), region or country, and the local time there. */
@Composable
internal fun Results(results: List<CityResult>, query: String, now: Instant, onSelect: (CityResult) -> Unit) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val shape = RoundedCornerShape(20.dp)
    val locale = Locale.getDefault()
    Column(Modifier.clip(shape).background(p.surface).border(1.dp, p.hairline, shape)) {
        results.forEachIndexed { i, city ->
            if (i > 0) HorizontalDivider(color = p.hairline)
            val time = clock(now, runCatching { ZoneId.of(city.tz) }.getOrDefault(ZoneId.of("UTC")))
            val region = listOfNotNull(city.admin1?.ifEmpty { null }, runCatching { Locale.Builder().setRegion(city.country).build().getDisplayCountry(locale) }.getOrNull()?.ifEmpty { null } ?: city.country).joinToString(", ")
            val typed = query.trim()
            Row(
                Modifier.fillMaxWidth().clickable { onSelect(city) }.semantics(mergeDescendants = true) {}.padding(horizontal = 20.dp, vertical = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    buildAnnotatedString {
                        val n = if (typed.isNotEmpty() && city.name.startsWith(typed, ignoreCase = true)) typed.length else 0
                        withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(city.name.take(n)) }
                        withStyle(SpanStyle(fontWeight = if (n == 0) FontWeight.SemiBold else FontWeight.Normal)) { append(city.name.drop(n)) }
                        append(" ")
                        withStyle(SpanStyle(color = p.inkSecondary)) { append(region) }
                    },
                    color = p.ink, fontSize = 17.sp, modifier = Modifier.weight(1f),
                )
                Text(context.catalogueOrNull("onb.result_now", mapOf("time" to time)) ?: time, color = p.inkSecondary, fontSize = 17.sp, style = tabular)
            }
        }
    }
}

/** The chosen city's sky right now (clear sky from the sun model until a place file exists). */
@Composable
private fun Preview(city: PlaceCity, now: Instant) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val sky = PlaceSky.clearSky(city, now)
    val caption = context.catalogue("onb.preview_caption", "city" to city.name)
    val time = clock(now, ZoneId.of(city.tz))
    val shadow = Shadow(p.skyTextShadow, blurRadius = 12f)
    Box(
        Modifier.fillMaxWidth().aspectRatio(2f).clip(RoundedCornerShape(Dimens.panelCorner))
            .clearAndSetSemantics { contentDescription = "$caption, $time" },
    ) {
        SkyCanvas(sky, Modifier.matchParentSize(), SkyShape.WIDE, city.skyLand, city.skySeed, SkyScrim.TOP)
        Column(Modifier.padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 24.dp)) {
            Text(caption, color = p.onSky, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, style = TextStyle(shadow = shadow))
            Text(time, color = p.onSky, fontSize = 56.sp, maxLines = 1, style = tabular.copy(shadow = shadow))
        }
    }
}

/** Home city (REQ-ONB-001, REQ-SET-001): the same on-device search, one tap to choose. */
@Composable
fun HomeCityPicker(onPick: (PlaceCity) -> Unit) {
    val context = LocalContext.current
    val p = LocalPalette.current
    var search by remember { mutableStateOf<CitySearch?>(null) }
    var query by remember { mutableStateOf("") }
    LaunchedEffect(Unit) { search = CityIndex.load(context) }
    val results = search?.search(query, limit = 8).orEmpty()
    Column(
        Modifier.fillMaxSize().background(p.background).safeDrawingPadding().imePadding().verticalScroll(rememberScrollState())
            .padding(horizontal = Dimens.gutter, vertical = 24.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        Field(context.catalogue("set.home_city"), query, { query = it }, context.catalogue("onb.city_placeholder"), KeyboardCapitalization.Words)
        if (results.isNotEmpty()) Results(results, query, Instant.now()) { onPick(PlaceCity.from(it)) }
    }
}
