package app.askyaway.android.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

/** The app palette, the same values as the iOS Theme (ios/SkyAway/Views/Theme.swift). */
@Immutable
data class Palette(
    val background: Color,
    val surface: Color,
    val ink: Color,
    val inkSecondary: Color,
    val outline: Color,
    val accent: Color,
    val hairline: Color,
    val track: Color,
    val bandNight: Color,
    val bandDay: Color,
    val bandTwilight: Color,
    val onAccent: Color = Color.White,
    val onSky: Color = Color.White,
    val skyTextShadow: Color = Color.Black.copy(alpha = 0.35f),
)

private val light = Palette(
    background = Color(0xFFECEDF2), surface = Color(0xFFFFFFFF), ink = Color(0xFF16181D),
    inkSecondary = Color(0xFF474C59), outline = Color(0xFF7C8190), accent = Color(0xFF1B3FA8),
    hairline = Color(0xFFDCDFE6), track = Color(0xFFE2E5EA),
    bandNight = Color(0xFF1C2242), bandDay = Color(0xFF8CC3F0), bandTwilight = Color(0xFFF2A65A),
)
private val dark = Palette(
    background = Color(0xFF0F1118), surface = Color(0xFF1A1D26), ink = Color(0xFFF2F3F7),
    inkSecondary = Color(0xFFB4B8C4), outline = Color(0xFF6B7080), accent = Color(0xFF5B7FE8),
    hairline = Color(0xFF2E3240), track = Color(0xFF2A2E39),
    bandNight = Color(0xFF1C2242), bandDay = Color(0xFF6FA8DA), bandTwilight = Color(0xFFE09048),
)

val LocalPalette = staticCompositionLocalOf { light }

@Composable
fun palette(): Palette = if (isSystemInDarkTheme()) dark else light

object Dimens {
    val panelCorner = 28.dp
    val cardCorner = 24.dp
    val gutter = 20.dp
}
