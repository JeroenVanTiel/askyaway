package app.askyaway.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import app.askyaway.core.sky.SkyInputs
import app.askyaway.core.sky.computeSky
import app.askyaway.core.sky.formatISO8601Seconds

/**
 * S13 shell: draws the current clear-sky gradient for the first stored place, or for Amsterdam
 * while there is none (onboarding and the real screens come in S14).
 */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val place = app.askyaway.core.places.PlaceStore(filesDir).places().firstOrNull()
        val sky = computeSky(
            SkyInputs(
                lat = place?.city?.lat ?: 52.374, lon = place?.city?.lon ?: 4.8897,
                timeUtc = formatISO8601Seconds((System.currentTimeMillis() / 1000 * 1000).toDouble()),
                cloudCover = 0.0, precipMm = 0.0, snowfallCm = 0.0, wmoCode = 0,
            ),
        )
        setContent { SkyGradient(sky.gradient.map(::parseHex)) }
    }
}

@Composable
private fun SkyGradient(stops: List<Color>) {
    Box(Modifier.fillMaxSize().background(Brush.verticalGradient(stops)))
}

/** "#RRGGBB" from the sky model to a Compose colour. */
internal fun parseHex(hex: String): Color = Color(0xFF000000 or hex.substring(1).toLong(16))
