package app.askyaway.android.ui

import android.provider.Settings
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import app.askyaway.core.sky.SkyExpected
import app.askyaway.core.sky.SkyLand
import app.askyaway.core.sky.SkyScrim
import app.askyaway.core.sky.SkyShape
import app.askyaway.sky.SkyArtAsset
import app.askyaway.sky.SkyPainter

/**
 * The sky (art v3) filling [modifier]'s bounds. It moves unless [animated] is false or the system's
 * animations are off (Settings > Accessibility > Remove animations), then it shows the still frame.
 * Decorative: the surrounding element carries the spoken label (NFR-005).
 */
@Composable
fun SkyCanvas(
    sky: SkyExpected,
    modifier: Modifier = Modifier,
    shape: SkyShape = SkyShape.TALL,
    land: SkyLand = SkyLand.HILLS,
    seed: Long = 1,
    scrim: SkyScrim = SkyScrim.NONE,
    animated: Boolean = true,
) {
    val context = LocalContext.current
    val painter = remember(sky, shape, land, seed, scrim) { SkyPainter(sky, SkyArtAsset.get(context), shape, land, seed, scrim) }
    val moving = animated && remember {
        Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) != 0f
    }
    val time = remember { mutableDoubleStateOf(0.0) }
    if (moving) {
        LaunchedEffect(Unit) {
            val start = withFrameNanos { it }
            while (true) withFrameNanos { time.doubleValue = (it - start) / 1e9 }
        }
    }
    Canvas(modifier.clearAndSetSemantics { }) {
        drawIntoCanvas { painter.draw(it.nativeCanvas, size.width, size.height, if (moving) time.doubleValue else null) }
    }
}
