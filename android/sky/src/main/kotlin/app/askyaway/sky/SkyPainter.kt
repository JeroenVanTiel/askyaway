// Android painter for sky art v3. SkyScene (core) builds the same scene as the web renderer (checked by
// SkySceneTest); this file only paints it on an android.graphics.Canvas and plays its motion. Time runs
// as in the web page: `time` seconds after the still frame (still_s in sky.v3.json), the frame widgets
// and reduced motion show. Group opacity is applied per shape (no offscreen layers), as on iOS.
package app.askyaway.sky

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import app.askyaway.core.sky.SkyArt
import app.askyaway.core.sky.SkyDrawNode
import app.askyaway.core.sky.SkyDrawing
import app.askyaway.core.sky.SkyExpected
import app.askyaway.core.sky.SkyLand
import app.askyaway.core.sky.SkyPaint
import app.askyaway.core.sky.SkyPathOp
import app.askyaway.core.sky.SkyScene
import app.askyaway.core.sky.SkyScrim
import app.askyaway.core.sky.SkyShape
import app.askyaway.core.sky.SkyView
import kotlin.math.max
import kotlin.math.roundToInt

/** assets/sky/sky.v3.json, bundled from the repository's /assets/sky (shared with web and iOS). */
object SkyArtAsset {
    @Volatile private var art: SkyArt? = null

    fun get(context: Context): SkyArt = art ?: synchronized(this) {
        art ?: SkyArt.parse(context.applicationContext.assets.open("sky.v3.json").bufferedReader().use { it.readText() }).also { art = it }
    }
}

/** The scene with its paths built once, ready to paint at any moment. */
class SkyPainter(
    sky: SkyExpected,
    art: SkyArt,
    shape: SkyShape = SkyShape.TALL,
    land: SkyLand = SkyLand.HILLS,
    seed: Long = 1,
    scrim: SkyScrim = SkyScrim.NONE,
) {
    private class Node(val node: SkyDrawNode, val path: Path?, val children: List<Node>)

    private val drawing = SkyDrawing(SkyScene.build(SkyView(sky), art, shape, land, seed, scrim))
    private val root = prepare(drawing.root)
    private val still = art.design.stillS
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val bounds = RectF()
    private val moved = Path()

    /** Width over height of the design (2:3 tall, 5:3 wide). */
    val aspectRatio: Float get() = (drawing.width / drawing.height).toFloat()

    /**
     * Paints the frame `time` seconds after the still frame (null: the still frame), filling
     * width x height px and keeping the bottom edge and the horizontal centre (SVG "xMidYMax slice").
     */
    fun draw(canvas: Canvas, width: Float, height: Float, time: Double? = null) {
        val scale = max(width / drawing.width, height / drawing.height).toFloat()
        val save = canvas.save()
        canvas.clipRect(0f, 0f, width, height)
        canvas.translate((width - drawing.width.toFloat() * scale) / 2, height - drawing.height.toFloat() * scale)
        canvas.scale(scale, scale)
        paint(root, canvas, still + (time ?: 0.0), 1.0)
        canvas.restoreToCount(save)
    }

    /** The still frame as a bitmap, for widgets and the share card. */
    fun bitmap(width: Int, height: Int): Bitmap =
        Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also { draw(Canvas(it), width.toFloat(), height.toFloat()) }

    private fun paint(n: Node, canvas: Canvas, t: Double, opacity: Double) {
        val op = opacity * n.node.opacityAt(t)
        if (op <= 0.001) return
        val tr = n.node.translationAt(t)
        val save = canvas.save()
        if (tr.x != 0.0 || tr.y != 0.0) canvas.translate(tr.x.toFloat(), tr.y.toFloat())
        if (tr.scale != 1.0) canvas.scale(tr.scale.toFloat(), tr.scale.toFloat())
        val base = n.path
        if (base == null) {
            for (child in n.children) paint(child, canvas, t, op)
            canvas.restoreToCount(save)
            return
        }
        // Hail falls by animating the circle's centre.
        val shape = n.node.shape
        val cy = n.node.cyAt(t)
        val path = if (shape is SkyDrawNode.Shape.Circle && cy != null && cy != shape.cy) {
            moved.set(base); moved.offset(0f, (cy - shape.cy).toFloat()); moved
        } else base
        when (val fill = n.node.fill) {
            is SkyPaint.Colour -> {
                paint.reset(); paint.isAntiAlias = true; paint.style = Paint.Style.FILL
                paint.color = colour(fill.hex, fill.opacity * op)
                canvas.drawPath(path, paint)
            }
            is SkyPaint.Gradient -> {
                paint.reset(); paint.isAntiAlias = true; paint.style = Paint.Style.FILL
                path.computeBounds(bounds, true)
                paint.shader = LinearGradient(
                    bounds.left, bounds.top, bounds.left, bounds.bottom,
                    fill.stops.map { colour(it.hex, it.opacity * op) }.toIntArray(),
                    fill.stops.map { it.offset.toFloat() }.toFloatArray(),
                    Shader.TileMode.CLAMP,
                )
                canvas.drawPath(path, paint)
                paint.shader = null
            }
            null -> Unit
        }
        n.node.stroke?.let { s ->
            paint.reset(); paint.isAntiAlias = true; paint.style = Paint.Style.STROKE
            paint.color = colour(s.hex, op)
            paint.strokeWidth = s.width.toFloat()
            paint.strokeCap = if (s.roundCap) Paint.Cap.ROUND else Paint.Cap.BUTT
            paint.strokeJoin = if (s.roundJoin) Paint.Join.ROUND else Paint.Join.MITER
            canvas.drawPath(path, paint)
        }
        canvas.restoreToCount(save)
    }

    private companion object {
        fun prepare(n: SkyDrawNode): Node = Node(n, n.shape?.let(::path), n.children.map(::prepare))

        fun path(shape: SkyDrawNode.Shape): Path = Path().apply {
            when (shape) {
                is SkyDrawNode.Shape.Rect -> {
                    val r = minOf(shape.rx, shape.w / 2, shape.h / 2).toFloat()
                    addRoundRect(shape.x.toFloat(), shape.y.toFloat(), (shape.x + shape.w).toFloat(), (shape.y + shape.h).toFloat(), r, r, Path.Direction.CW)
                }
                is SkyDrawNode.Shape.Circle -> addCircle(shape.cx.toFloat(), shape.cy.toFloat(), shape.r.toFloat(), Path.Direction.CW)
                is SkyDrawNode.Shape.Line -> { moveTo(shape.x1.toFloat(), shape.y1.toFloat()); lineTo(shape.x2.toFloat(), shape.y2.toFloat()) }
                is SkyDrawNode.Shape.Path -> for (op in shape.ops) when (op) {
                    is SkyPathOp.Move -> moveTo(op.x.toFloat(), op.y.toFloat())
                    is SkyPathOp.Line -> lineTo(op.x.toFloat(), op.y.toFloat())
                    is SkyPathOp.Quad -> quadTo(op.cx.toFloat(), op.cy.toFloat(), op.x.toFloat(), op.y.toFloat())
                    is SkyPathOp.Cubic -> cubicTo(op.ax.toFloat(), op.ay.toFloat(), op.bx.toFloat(), op.by.toFloat(), op.x.toFloat(), op.y.toFloat())
                    SkyPathOp.Close -> close()
                }
            }
        }

        /** `#RRGGBB` and an opacity to an ARGB int. */
        fun colour(hex: String, opacity: Double): Int {
            val rgb = hex.drop(1).toIntOrNull(16) ?: 0
            val a = (opacity.coerceIn(0.0, 1.0) * 255).roundToInt()
            return (a shl 24) or (rgb and 0xFFFFFF)
        }
    }
}
