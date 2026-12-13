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
    val onAccent: Color = Color.White,
    val onSky: Color = Color.White,
    val skyTextShadow: Color = Color.Black.copy(alpha = 0.35f),
)

private val light = Palette(
    background = Color(0xFFECEDF2), surface = Color(0xFFFFFFFF), ink = Color(0xFF16181D),
    inkSecondary = Color(0xFF474C59), outline = Color(0xFF7C8190), accent = Color(0xFF1B3FA8),
)
private val dark = Palette(
    background = Color(0xFF0F1118), surface = Color(0xFF1A1D26), ink = Color(0xFFF2F3F7),
    inkSecondary = Color(0xFFB4B8C4), outline = Color(0xFF6B7080), accent = Color(0xFF5B7FE8),
)

val LocalPalette = staticCompositionLocalOf { light }

@Composable
fun palette(): Palette = if (isSystemInDarkTheme()) dark else light

object Dimens {
    val panelCorner = 28.dp
    val cardCorner = 24.dp
    val gutter = 20.dp
}
