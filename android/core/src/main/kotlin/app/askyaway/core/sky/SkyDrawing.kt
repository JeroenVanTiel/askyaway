// Turns a sky scene (SkyElement tree) into plain drawing data once, and evaluates its SMIL motion at a
// moment: linear keyframes with optional keyTimes, `begin` offsets and indefinite repeats; animated
// translate, opacity and circle cy, the only attributes the web renderer animates. Port of
// SkyDrawing.swift; the Android painter draws the result.
package app.askyaway.core.sky

import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan

/** Absolute path commands; arcs are converted to cubic curves. */
sealed interface SkyPathOp {
    data class Move(val x: Double, val y: Double) : SkyPathOp
    data class Line(val x: Double, val y: Double) : SkyPathOp
    data class Quad(val cx: Double, val cy: Double, val x: Double, val y: Double) : SkyPathOp
    data class Cubic(val ax: Double, val ay: Double, val bx: Double, val by: Double, val x: Double, val y: Double) : SkyPathOp
    data object Close : SkyPathOp
}

object SkyPathData {
    private sealed interface Token {
        data class Command(val c: Char) : Token
        data class Number(val v: Double) : Token
    }

    /** SVG path data with M, L, H, V, Q, T, C, A and Z, absolute or relative. */
    fun parse(d: String): List<SkyPathOp> {
        val tokens = mutableListOf<Token>()
        var i = 0
        while (i < d.length) {
            val ch = d[i]
            if (ch.isLetter() && ch != 'e' && ch != 'E') {
                tokens += Token.Command(ch); i++
            } else if (ch == '-' || ch == '+' || ch == '.' || ch.isDigit()) {
                var j = i + 1
                var dot = ch == '.'
                while (j < d.length) {
                    val c = d[j]
                    if (c.isDigit()) j++
                    else if (c == '.' && !dot) { dot = true; j++ }
                    else if (c == 'e' || c == 'E') {
                        j++
                        if (j < d.length && (d[j] == '-' || d[j] == '+')) j++
                    } else break
                }
                tokens += Token.Number(d.substring(i, j).toDoubleOrNull() ?: 0.0); i = j
            } else {
                i++
            }
        }

        val ops = mutableListOf<SkyPathOp>()
        var k = 0
        var cmd = 'M'
        var cx = 0.0
        var cy = 0.0
        var sx = 0.0
        var sy = 0.0
        var lastQuad: Pair<Double, Double>? = null
        fun num(): Double = (tokens.getOrNull(k++) as? Token.Number)?.v ?: 0.0
        fun hasNumber() = tokens.getOrNull(k) is Token.Number

        while (k < tokens.size) {
            val t = tokens[k]
            if (t is Token.Command) {
                cmd = t.c; k++
                if (cmd == 'Z' || cmd == 'z') { ops += SkyPathOp.Close; cx = sx; cy = sy; lastQuad = null; continue }
            } else if (!hasNumber()) { k++; continue }
            val rel = cmd.isLowerCase()
            val ox = if (rel) cx else 0.0
            val oy = if (rel) cy else 0.0
            var quad: Pair<Double, Double>? = null
            when (cmd.uppercaseChar()) {
                'M' -> {
                    cx = ox + num(); cy = oy + num(); sx = cx; sy = cy
                    ops += SkyPathOp.Move(cx, cy)
                    cmd = if (rel) 'l' else 'L'
                }
                'L' -> { cx = ox + num(); cy = oy + num(); ops += SkyPathOp.Line(cx, cy) }
                'H' -> { cx = ox + num(); ops += SkyPathOp.Line(cx, cy) }
                'V' -> { cy = oy + num(); ops += SkyPathOp.Line(cx, cy) }
                'Q' -> {
                    val qx = ox + num()
                    val qy = oy + num()
                    cx = ox + num(); cy = oy + num()
                    ops += SkyPathOp.Quad(qx, qy, cx, cy); quad = qx to qy
                }
                'T' -> {
                    val (qx, qy) = lastQuad?.let { (2 * cx - it.first) to (2 * cy - it.second) } ?: (cx to cy)
                    cx = ox + num(); cy = oy + num()
                    ops += SkyPathOp.Quad(qx, qy, cx, cy); quad = qx to qy
                }
                'C' -> {
                    val a = ox + num()
                    val b = oy + num()
                    val c = ox + num()
                    val e = oy + num()
                    cx = ox + num(); cy = oy + num()
                    ops += SkyPathOp.Cubic(a, b, c, e, cx, cy)
                }
                'A' -> {
                    val rx = num()
                    val ry = num()
                    val rot = num()
                    val large = num() != 0.0
                    val sweep = num() != 0.0
                    val x = ox + num()
                    val y = oy + num()
                    ops += arc(cx, cy, rx, ry, rot, large, sweep, x, y)
                    cx = x; cy = y
                }
                else -> k++
            }
            lastQuad = quad
        }
        return ops
    }

    /** Endpoint arc to cubic curves (SVG implementation notes, F.6.5). */
    internal fun arc(
        x1: Double, y1: Double, rxIn: Double, ryIn: Double, rotation: Double, large: Boolean, sweep: Boolean,
        x2: Double, y2: Double,
    ): List<SkyPathOp> {
        if (x1 == x2 && y1 == y2) return emptyList()
        var rx = abs(rxIn)
        var ry = abs(ryIn)
        if (rx == 0.0 || ry == 0.0) return listOf(SkyPathOp.Line(x2, y2))
        val phi = rotation * Math.PI / 180
        val cosP = cos(phi)
        val sinP = sin(phi)
        val dx = (x1 - x2) / 2
        val dy = (y1 - y2) / 2
        val x1p = cosP * dx + sinP * dy
        val y1p = -sinP * dx + cosP * dy
        val lambda = x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry)
        if (lambda > 1) { rx *= sqrt(lambda); ry *= sqrt(lambda) }
        val num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
        val den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        val coef = (if (large != sweep) 1.0 else -1.0) * sqrt(max(0.0, num / den))
        val cxp = coef * rx * y1p / ry
        val cyp = -coef * ry * x1p / rx
        val cx = cosP * cxp - sinP * cyp + (x1 + x2) / 2
        val cy = sinP * cxp + cosP * cyp + (y1 + y2) / 2
        fun angle(ux: Double, uy: Double, vx: Double, vy: Double) = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        val ux = (x1p - cxp) / rx
        val uy = (y1p - cyp) / ry
        val theta1 = angle(1.0, 0.0, ux, uy)
        var delta = angle(ux, uy, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
        if (!sweep && delta > 0) delta -= 2 * Math.PI
        if (sweep && delta < 0) delta += 2 * Math.PI
        val n = max(1, ceil(abs(delta) / (Math.PI / 2)).toInt())
        val step = delta / n
        val t = 4.0 / 3 * tan(step / 4)
        fun map(px: Double, py: Double) = (cx + rx * cosP * px - ry * sinP * py) to (cy + rx * sinP * px + ry * cosP * py)
        return (0 until n).map { s ->
            val a1 = theta1 + s * step
            val a2 = a1 + step
            val c1 = map(cos(a1) - t * sin(a1), sin(a1) + t * cos(a1))
            val c2 = map(cos(a2) + t * sin(a2), sin(a2) - t * cos(a2))
            val end = if (s == n - 1) x2 to y2 else map(cos(a2), sin(a2))
            SkyPathOp.Cubic(c1.first, c1.second, c2.first, c2.second, end.first, end.second)
        }
    }
}

/** One SMIL animation: linear keyframes repeating forever from `begin`. */
data class SkyAnimation(
    val target: Target,
    val values: List<List<Double>>,
    val keyTimes: List<Double>,
    val dur: Double,
    val begin: Double,
) {
    enum class Target { TRANSLATE, OPACITY, CY }

    /** The animated value at document time t; null before `begin` (the element keeps its own value). */
    fun valueAt(t: Double): List<Double>? {
        if (t < begin || dur <= 0) return null
        val first = values.firstOrNull() ?: return null
        if (values.size == 1) return first
        val p = ((t - begin).rem(dur)) / dur
        for (i in 0 until values.size - 1) {
            if (p <= keyTimes[i + 1]) {
                val span = keyTimes[i + 1] - keyTimes[i]
                val u = if (span > 0) (p - keyTimes[i]) / span else 1.0
                return values[i].zip(values[i + 1]) { a, b -> a + (b - a) * u }
            }
        }
        return values.last()
    }
}

data class SkyStop(val offset: Double, val hex: String, val opacity: Double)

/** A flat colour or a vertical gradient over the shape's bounds. */
sealed interface SkyPaint {
    data class Colour(val hex: String, val opacity: Double) : SkyPaint
    data class Gradient(val stops: List<SkyStop>) : SkyPaint
}

data class SkyStroke(val hex: String, val width: Double, val roundCap: Boolean, val roundJoin: Boolean)

data class SkyDrawNode(
    /** Null for a group. */
    val shape: Shape? = null,
    val children: List<SkyDrawNode> = emptyList(),
    val translateX: Double = 0.0,
    val translateY: Double = 0.0,
    val scale: Double = 1.0,
    val opacity: Double = 1.0,
    val fill: SkyPaint? = null,
    val stroke: SkyStroke? = null,
    val animations: List<SkyAnimation> = emptyList(),
) {
    sealed interface Shape {
        data class Rect(val x: Double, val y: Double, val w: Double, val h: Double, val rx: Double) : Shape
        data class Circle(val cx: Double, val cy: Double, val r: Double) : Shape
        data class Line(val x1: Double, val y1: Double, val x2: Double, val y2: Double) : Shape
        data class Path(val ops: List<SkyPathOp>) : Shape
    }

    data class Transform(val x: Double, val y: Double, val scale: Double)

    /** Translation at time t: an animated translate replaces the element's own transform (no `additive`). */
    fun translationAt(t: Double): Transform {
        animations.firstOrNull { it.target == SkyAnimation.Target.TRANSLATE }?.valueAt(t)?.let {
            return Transform(it[0], it.getOrElse(1) { 0.0 }, 1.0)
        }
        return Transform(translateX, translateY, scale)
    }

    fun opacityAt(t: Double): Double =
        animations.firstOrNull { it.target == SkyAnimation.Target.OPACITY }?.valueAt(t)?.firstOrNull() ?: opacity

    /** Circle centre y at time t (hail falls by animating cy); null for other shapes or no motion. */
    fun cyAt(t: Double): Double? =
        if (shape is Shape.Circle) animations.firstOrNull { it.target == SkyAnimation.Target.CY }?.valueAt(t)?.firstOrNull() else null
}

/** A scene ready to draw: design-unit size and the node tree. */
class SkyDrawing(svg: SkyElement) {
    val width: Double
    val height: Double
    val root: SkyDrawNode

    init {
        val box = (svg["viewBox"] ?: "0 0 280 420").split(" ").mapNotNull { it.toDoubleOrNull() }
        width = if (box.size == 4) box[2] else 280.0
        height = if (box.size == 4) box[3] else 420.0
        val gradients = mutableMapOf<String, List<SkyStop>>()
        collectGradients(svg, gradients)
        root = node(svg, null, gradients) ?: SkyDrawNode()
    }

    private companion object {
        fun collectGradients(e: SkyElement, out: MutableMap<String, List<SkyStop>>) {
            val id = e["id"]
            if (e.name == "linearGradient" && id != null) {
                out[id] = e.children.filter { it.name == "stop" }.map {
                    SkyStop(it["offset"]?.toDoubleOrNull() ?: 0.0, it["stop-color"] ?: "#000000", it["stop-opacity"]?.toDoubleOrNull() ?: 1.0)
                }
            }
            e.children.forEach { collectGradients(it, out) }
        }

        fun number(e: SkyElement, key: String, fallback: Double = 0.0) = e[key]?.toDoubleOrNull() ?: fallback

        fun paint(value: String?, opacity: Double, gradients: Map<String, List<SkyStop>>): SkyPaint? {
            if (value == null || value == "none") return null
            if (value.startsWith("url(#")) return gradients[value.drop(5).dropLast(1)]?.let { SkyPaint.Gradient(it) }
            return SkyPaint.Colour(value, opacity)
        }

        fun animation(e: SkyElement): SkyAnimation? {
            val target = when {
                e.name == "animateTransform" && e["attributeName"] == "transform" -> SkyAnimation.Target.TRANSLATE
                e.name == "animate" && e["attributeName"] == "opacity" -> SkyAnimation.Target.OPACITY
                e.name == "animate" && e["attributeName"] == "cy" -> SkyAnimation.Target.CY
                else -> return null
            }
            val values = (e["values"] ?: "").split(";").filter { it.isNotEmpty() }.map { v ->
                v.split(" ").mapNotNull { it.toDoubleOrNull() }
            }
            if (values.isEmpty()) return null
            val keyTimes = e["keyTimes"]?.split(";")?.mapNotNull { it.toDoubleOrNull() }
                ?: values.indices.map { if (values.size > 1) it.toDouble() / (values.size - 1) else 0.0 }
            fun seconds(s: String?) = s?.removeSuffix("s")?.toDoubleOrNull() ?: 0.0
            return SkyAnimation(target, values, keyTimes, seconds(e["dur"]), seconds(e["begin"]))
        }

        fun node(e: SkyElement, inheritedFill: String?, gradients: Map<String, List<SkyStop>>): SkyDrawNode? {
            val fillValue = e["fill"] ?: inheritedFill
            var tx = 0.0
            var ty = 0.0
            var scale = 1.0
            e["transform"]?.let { t ->
                val nums = t.split('(', ')', ',', ' ').mapNotNull { it.toDoubleOrNull() }
                if (nums.size >= 2) { tx = nums[0]; ty = nums[1] }
                if ("scale" in t && nums.size >= 3) scale = nums[2]
            }
            val base = SkyDrawNode(
                translateX = tx, translateY = ty, scale = scale, opacity = number(e, "opacity", 1.0),
                animations = e.children.mapNotNull(::animation),
            )
            val shape = when (e.name) {
                "svg", "g" -> return base.copy(children = e.children.mapNotNull { node(it, fillValue, gradients) })
                "rect" -> SkyDrawNode.Shape.Rect(number(e, "x"), number(e, "y"), number(e, "width"), number(e, "height"), number(e, "rx"))
                "circle" -> SkyDrawNode.Shape.Circle(number(e, "cx"), number(e, "cy"), number(e, "r"))
                "line" -> SkyDrawNode.Shape.Line(number(e, "x1"), number(e, "y1"), number(e, "x2"), number(e, "y2"))
                "path" -> SkyDrawNode.Shape.Path(SkyPathData.parse(e["d"] ?: ""))
                else -> return null
            }
            // SVG default fill is black; lines have no area to fill.
            val fill = if (e.name == "line") null else paint(fillValue ?: "#000000", number(e, "fill-opacity", 1.0), gradients)
            val stroke = e["stroke"]?.takeIf { it != "none" }?.let {
                SkyStroke(it, number(e, "stroke-width", 1.0), e["stroke-linecap"] == "round", e["stroke-linejoin"] == "round")
            }
            return base.copy(shape = shape, fill = fill, stroke = stroke)
        }
    }
}
