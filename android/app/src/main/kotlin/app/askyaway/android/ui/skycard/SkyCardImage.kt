package app.askyaway.android.ui.skycard

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.core.content.FileProvider
import app.askyaway.android.catalogue
import app.askyaway.core.moments.SkyCardModel
import app.askyaway.core.sky.SkyScrim
import app.askyaway.core.sky.SkyShape
import app.askyaway.sky.SkyArtAsset
import app.askyaway.sky.SkyPainter
import java.io.File

/** The public site; a sky card links to `<site>/s/<city_id>` (REQ-MOM-005). */
const val SITE_BASE = "https://askyaway.app"

/**
 * The shared image, drawn on the device: sky with city, time and temperature, the card title, then a
 * night band with the message, the warning note and the signature. Never the display name.
 */
object SkyCardImage {
    private const val WIDTH = 1080
    private const val PAD = 72f
    private const val BAND_NIGHT = 0xFF1C2242.toInt()
    private const val CORNER = 84f

    fun render(context: Context, model: SkyCardModel, message: String): Bitmap {
        val w = WIDTH
        val skyH = (w / 1.15f).toInt()
        val textW = (w - 2 * PAD).toInt()
        fun paint(size: Float, bold: Boolean = false, alpha: Int = 255) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            this.alpha = alpha
            textSize = size
            typeface = Typeface.create(Typeface.SANS_SERIF, if (bold) Typeface.BOLD else Typeface.NORMAL)
        }
        fun layout(text: String, p: TextPaint, maxLines: Int) =
            StaticLayout.Builder.obtain(text, 0, text.length, p, textW)
                .setAlignment(Layout.Alignment.ALIGN_NORMAL).setMaxLines(maxLines).setEllipsize(TextUtils.TruncateAt.END).build()

        val line = message.trim()
        val bandLayouts = listOfNotNull(
            line.takeIf { it.isNotEmpty() }?.let { layout(it, paint(60f), 3) },
            model.warningNote?.let { layout(it, paint(40f, alpha = 217), 4) },
            model.signature?.let { layout(it, paint(46f, alpha = 178), 2) },
        )
        val gap = 18f
        val bandH = (2 * 60f + bandLayouts.sumOf { it.height } + gap * (bandLayouts.size - 1).coerceAtLeast(0)).toInt()
        val bitmap = Bitmap.createBitmap(w, skyH + bandH, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.clipPath(Path().apply { addRoundRect(RectF(0f, 0f, w.toFloat(), (skyH + bandH).toFloat()), CORNER, CORNER, Path.Direction.CW) })

        // Sky.
        canvas.save()
        canvas.clipRect(0, 0, w, skyH)
        SkyPainter(model.sky, SkyArtAsset.get(context), SkyShape.WIDE, model.land, model.seed, SkyScrim.CARD)
            .draw(canvas, w.toFloat(), skyH.toFloat(), null)
        canvas.restore()

        // Text on the sky, with a soft shadow for contrast.
        val shadow = 0x59000000
        val top = paint(52f).apply { setShadowLayer(18f, 0f, 0f, shadow); fontFeatureSettings = "tnum" }
        val label = "${model.cityName} · ${model.localTime}"
        canvas.drawText(TextUtils.ellipsize(label, top, textW * 0.72f, TextUtils.TruncateAt.END).toString(), PAD, PAD + 52f, top)
        model.temperature?.let { t ->
            val tp = paint(72f).apply { setShadowLayer(18f, 0f, 0f, shadow); fontFeatureSettings = "tnum"; textAlign = Paint.Align.RIGHT }
            canvas.drawText(t, w - PAD, PAD + 60f, tp)
        }
        model.cardTitle?.let { title ->
            val tl = layout(title, paint(132f, bold = true).apply { setShadowLayer(18f, 0f, 0f, shadow) }, 2)
            canvas.save()
            canvas.translate(PAD, (skyH - tl.height) / 2f + 40f)
            tl.draw(canvas)
            canvas.restore()
        }

        // Night band.
        canvas.drawRect(0f, skyH.toFloat(), w.toFloat(), (skyH + bandH).toFloat(), Paint().apply { color = BAND_NIGHT })
        var y = skyH + 60f
        for (l in bandLayouts) {
            canvas.save()
            canvas.translate(PAD, y)
            l.draw(canvas)
            canvas.restore()
            y += l.height + gap
        }
        return bitmap
    }

    /** Opens the system share sheet with the card image and the line plus link. */
    fun share(context: Context, model: SkyCardModel, message: String) {
        val dir = File(context.cacheDir, "shared").apply { mkdirs() }
        val file = File(dir, "sky-card.png")
        file.outputStream().use { render(context, model, message).compress(Bitmap.CompressFormat.PNG, 100, it) }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val send = Intent(Intent.ACTION_SEND)
            .setType("image/png")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .putExtra(Intent.EXTRA_TEXT, model.shareText(message, SITE_BASE))
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = android.content.ClipData.newRawUri(null, uri)
        context.startActivity(Intent.createChooser(send, context.catalogue("card.send")))
    }
}
