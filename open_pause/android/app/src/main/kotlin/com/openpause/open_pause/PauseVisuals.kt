package com.openpause.open_pause

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PathMeasure
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.SweepGradient
import android.os.SystemClock
import android.view.Choreographer
import android.view.View
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/*
 * Custom-drawn visuals for the pause screen. Everything is drawn on the main canvas with
 * hardware acceleration and without allocating in onDraw, so a frame costs well under a
 * millisecond. Continuous motion is driven by [Ticker] (one Choreographer callback per
 * visual that is on screen) and stops as soon as the pause is hidden.
 */

internal fun alphaOf(c: Int, a: Float): Int =
    Color.argb((a.coerceIn(0f, 1f) * 255f).toInt(), Color.red(c), Color.green(c), Color.blue(c))

internal fun lighten(c: Int, f: Float): Int = Color.rgb(
    (Color.red(c) + (255 - Color.red(c)) * f).toInt(),
    (Color.green(c) + (255 - Color.green(c)) * f).toInt(),
    (Color.blue(c) + (255 - Color.blue(c)) * f).toInt(),
)

internal fun darken(c: Int, f: Float): Int = Color.rgb(
    (Color.red(c) * (1f - f)).toInt(),
    (Color.green(c) * (1f - f)).toInt(),
    (Color.blue(c) * (1f - f)).toInt(),
)

/** Smooth in-and-out curve: 0 -> 1 with a gentle start and end. */
internal fun easeInOut(p: Float): Float = (1f - cos(PI.toFloat() * p.coerceIn(0f, 1f))) / 2f

/** A radial gradient of radius 1 at the origin that fades out smoothly; scale it with [place]. */
internal fun softGlow(color: Int, a: Float): Shader = RadialGradient(
    0f, 0f, 1f,
    intArrayOf(alphaOf(color, a), alphaOf(color, a * 0.4f), alphaOf(color, 0f)),
    floatArrayOf(0f, 0.45f, 1f), Shader.TileMode.CLAMP,
)

/** Puts a unit-radius [shader] at ([cx], [cy]) with radius [r] and attaches it to this paint. */
internal fun Paint.place(shader: Shader, m: Matrix, cx: Float, cy: Float, r: Float) {
    m.setScale(r, r)
    m.postTranslate(cx, cy)
    shader.setLocalMatrix(m)
    this.shader = shader
}

/** Calls [onFrame] with the seconds since [start] on every display frame until [stop]. */
class Ticker(private val onFrame: (seconds: Float) -> Unit) : Choreographer.FrameCallback {
    private var t0 = 0L
    var running = false
        private set

    fun start() {
        if (running) return
        running = true
        t0 = SystemClock.uptimeMillis()
        Choreographer.getInstance().postFrameCallback(this)
    }

    fun stop() {
        running = false
        Choreographer.getInstance().removeFrameCallback(this)
    }

    override fun doFrame(frameTimeNanos: Long) {
        if (!running) return
        onFrame((SystemClock.uptimeMillis() - t0) / 1000f)
        if (running) Choreographer.getInstance().postFrameCallback(this)
    }
}

/** Slow drifting glows of the accent colour behind the whole pause screen. */
class AmbientBackground(private val ui: Ui) : View(ui.ctx) {
    private var accent = Color.parseColor("#3E7CB1")
    private var shaders: Array<Shader> = build(accent)
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val m = Matrix()
    private var phase = 0f // 0..1, one full drift every 40 s
    private val ticker = Ticker { secs -> phase = (secs / 40f) % 1f; invalidate() }

    private fun build(c: Int): Array<Shader> =
        arrayOf(softGlow(c, 0.34f), softGlow(c, 0.24f), softGlow(c, 0.20f))

    fun setAccent(c: Int) { accent = c; shaders = build(c); invalidate() }

    /** Animated drift, or one static frame when motion is reduced. */
    fun start() { if (ui.reduceMotion) { stop(); invalidate() } else ticker.start() }
    fun stop() = ticker.stop()

    override fun onDraw(c: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        if (w <= 0f) return
        val a = phase * 2f * PI.toFloat()
        blob(c, 0, w * (0.28f + 0.12f * sin(a)), h * (0.24f + 0.07f * cos(2f * a)), w * 0.95f)
        blob(c, 1, w * (0.80f + 0.10f * cos(a)), h * (0.58f + 0.09f * sin(a)), w * 1.05f)
        blob(c, 2, w * (0.40f + 0.14f * sin(2f * a)), h * (0.95f + 0.04f * cos(a)), w * 0.90f)
    }

    private fun blob(c: Canvas, i: Int, cx: Float, cy: Float, r: Float) {
        paint.place(shaders[i], m, cx, cy, r)
        c.drawCircle(cx, cy, r, paint)
    }
}

/** The breathing orb: a glowing sphere that swells and settles, with soft ripples. */
class OrbView(private val ui: Ui) : View(ui.ctx) {
    /** 0 = fully breathed out, 1 = fully breathed in. */
    var breath = 0.7f
    var time = 0f
    var ripples = true

    private var accent = Color.parseColor("#3E7CB1")
    private var glowS: Shader = softGlow(accent, 0.6f)
    private var coreS: Shader = core(accent)
    private val m = Matrix()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = ui.dp(2).toFloat()
    }
    private val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = ui.dp(1).toFloat(); color = Color.argb(70, 255, 255, 255)
    }

    private fun core(c: Int): Shader = RadialGradient(
        // Mid-tones only: the white countdown number must stay readable on pale accents too.
        0f, 0f, 1f, intArrayOf(lighten(c, 0.12f), darken(c, 0.25f), darken(c, 0.58f)),
        floatArrayOf(0f, 0.6f, 1f), Shader.TileMode.CLAMP,
    )

    fun setAccent(c: Int) { accent = c; glowS = softGlow(c, 0.6f); coreS = core(c); invalidate() }

    /** Largest core radius; the glow reaches twice as far, still inside the view. */
    fun maxRadius() = min(width, height) / 4f

    override fun onDraw(c: Canvas) {
        val cx = width / 2f
        val cy = height / 2f
        val r = maxRadius() * (0.52f + 0.48f * breath)
        if (r <= 0f) return

        paint.place(glowS, m, cx, cy, r * 2f)
        c.drawCircle(cx, cy, r * 2f, paint)

        if (ripples) {
            for (i in 0 until 3) {
                val q = ((time * 0.2f) + i / 3f) % 1f
                ring.color = alphaOf(lighten(accent, 0.3f), (1f - q) * (1f - q) * 0.4f)
                c.drawCircle(cx, cy, r * (1.04f + 0.6f * q), ring)
            }
        }

        // The highlight sits up and to the left of centre so the orb reads as a sphere.
        paint.place(coreS, m, cx - r * 0.16f, cy - r * 0.22f, r * 1.18f)
        c.drawCircle(cx, cy, r, paint)
        c.drawCircle(cx, cy, r - 1f, rim)
    }
}

/**
 * Box breathing: a light travels round a rounded square (one side per phase) while a soft
 * square inside swells on the way in and settles on the way out.
 */
class BoxView(private val ui: Ui) : View(ui.ctx) {
    /** Seconds into the 16-second cycle (in, hold, out, hold; four seconds each). */
    var t = 0f
        set(v) { field = v; invalidate() }

    private var accent = Color.parseColor("#3E7CB1")
    private val m = Matrix()
    private val track = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = ui.dp(3).toFloat(); color = Color.argb(46, 255, 255, 255)
    }
    private val trail = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = ui.dp(5).toFloat(); strokeCap = Paint.Cap.ROUND
    }
    private val headPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private var glowS: Shader = softGlow(accent, 0.8f)

    private val path = Path()
    private val seg = Path()
    private val measure = PathMeasure()
    private val pos = FloatArray(2)
    private val oval = RectF()
    private var len = 1f
    private var side = 0f
    private var corner = 0f

    fun setAccent(c: Int) {
        accent = c; glowS = softGlow(c, 0.8f); rebuildFill(); invalidate()
    }

    private fun rebuildFill() {
        fill.shader = android.graphics.LinearGradient(
            0f, 0f, 0f, max(1, height).toFloat(),
            alphaOfSafe(darken(accent, 0.18f), 0.92f), alphaOfSafe(darken(accent, 0.52f), 0.92f), Shader.TileMode.CLAMP)
    }

    private fun alphaOfSafe(c: Int, a: Float) = alphaOf(c, a)

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        side = min(w, h) * 0.82f
        corner = side * 0.2f
        val l = (w - side) / 2f
        val tp = (h - side) / 2f
        val r = l + side
        val b = tp + side
        val c = corner
        path.rewind()
        path.moveTo(l + c, tp)
        path.lineTo(r - c, tp)
        oval.set(r - 2 * c, tp, r, tp + 2 * c); path.arcTo(oval, -90f, 90f)
        path.lineTo(r, b - c)
        oval.set(r - 2 * c, b - 2 * c, r, b); path.arcTo(oval, 0f, 90f)
        path.lineTo(l + c, b)
        oval.set(l, b - 2 * c, l + 2 * c, b); path.arcTo(oval, 90f, 90f)
        path.lineTo(l, tp + c)
        oval.set(l, tp, l + 2 * c, tp + 2 * c); path.arcTo(oval, 180f, 90f)
        path.close()
        measure.setPath(path, true)
        len = max(1f, measure.length)
        rebuildFill()
    }

    /** 0..1: how full the breath is at second [sec] of the cycle. */
    private fun breathAt(sec: Float): Float {
        val p = (sec / 4f).toInt().coerceIn(0, 3)
        val into = (sec - p * 4f) / 4f
        return when (p) {
            0 -> easeInOut(into)
            1 -> 1f
            2 -> 1f - easeInOut(into)
            else -> 0f
        }
    }

    override fun onDraw(c: Canvas) {
        if (side <= 0f) return
        val cx = width / 2f
        val cy = height / 2f
        c.drawPath(path, track)

        val half = side / 2f * (0.40f + 0.46f * breathAt(t))
        val rad = corner * (0.40f + 0.46f * breathAt(t)) * 0.9f
        c.drawRoundRect(cx - half, cy - half, cx + half, cy + half, rad, rad, fill)

        val d = (t / 16f).coerceIn(0f, 1f) * len
        val trailLen = len * 0.24f
        for (k in 0 until 3) {
            trail.color = alphaOf(lighten(accent, 0.35f), 0.85f - 0.3f * k)
            drawSegment(c, d - trailLen * (k + 1) / 3f, d - trailLen * k / 3f)
        }

        measure.getPosTan(d, pos, null)
        glowPaint.place(glowS, m, pos[0], pos[1], ui.dp(26).toFloat())
        c.drawCircle(pos[0], pos[1], ui.dp(26).toFloat(), glowPaint)
        headPaint.color = lighten(accent, 0.75f)
        c.drawCircle(pos[0], pos[1], ui.dp(6).toFloat(), headPaint)
    }

    /** Draws the part of the outline between distances [a0] and [a1], wrapping past the start. */
    private fun drawSegment(c: Canvas, a0: Float, a1: Float) {
        if (a1 <= 0f) { drawSegment(c, a0 + len, a1 + len); return }
        if (a0 < 0f) {
            seg.rewind(); measure.getSegment(a0 + len, len, seg, true); c.drawPath(seg, trail)
            seg.rewind(); measure.getSegment(0f, a1, seg, true); c.drawPath(seg, trail)
        } else {
            seg.rewind(); measure.getSegment(a0, a1, seg, true); c.drawPath(seg, trail)
        }
    }
}

/** A thin progress ring with a soft glow inside; used by the quiet countdown. */
class RingView(private val ui: Ui) : View(ui.ctx) {
    /** 1 = full, 0 = empty. */
    var progress = 1f
        set(v) { field = v; invalidate() }
    var time = 0f

    private var accent = Color.parseColor("#3E7CB1")
    private val m = Matrix()
    private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val track = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = ui.dp(6).toFloat(); color = Color.argb(34, 255, 255, 255)
    }
    private val arc = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = ui.dp(6).toFloat(); strokeCap = Paint.Cap.ROUND
    }
    private val dot = Paint(Paint.ANTI_ALIAS_FLAG)
    private var glowS: Shader = softGlow(accent, 0.45f)
    private val oval = RectF()

    fun setAccent(c: Int) { accent = c; glowS = softGlow(c, 0.45f); buildArc(); invalidate() }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) { buildArc() }

    private fun buildArc() {
        val s = SweepGradient(width / 2f, height / 2f, accent, lighten(accent, 0.55f))
        val rot = Matrix()
        rot.setRotate(-90f, width / 2f, height / 2f)
        s.setLocalMatrix(rot)
        arc.shader = s
    }

    override fun onDraw(c: Canvas) {
        val cx = width / 2f
        val cy = height / 2f
        val r = min(width, height) / 2f - track.strokeWidth * 1.5f
        if (r <= 0f) return
        val breathe = 1f + 0.035f * sin(time * 1.6f)
        glowPaint.place(glowS, m, cx, cy, r * 1.15f * breathe)
        c.drawCircle(cx, cy, r * 1.15f * breathe, glowPaint)
        oval.set(cx - r, cy - r, cx + r, cy + r)
        c.drawOval(oval, track)
        val p = progress.coerceIn(0f, 1f)
        if (p > 0f) {
            c.drawArc(oval, -90f, 360f * p, false, arc)
            val ang = (-90f + 360f * p) * PI.toFloat() / 180f
            dot.color = lighten(accent, 0.7f)
            c.drawCircle(cx + r * cos(ang), cy + r * sin(ang), track.strokeWidth * 0.8f, dot)
        }
    }
}

/** Rings that drift outward from the centre, like looking down a long, calm tunnel. */
class RippleView(private val ui: Ui) : View(ui.ctx) {
    var time = 0f
    var moving = true

    private var accent = Color.parseColor("#3E7CB1")
    private val m = Matrix()
    private val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = ui.dp(2).toFloat()
    }
    private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private var glowS: Shader = softGlow(accent, 0.5f)

    fun setAccent(c: Int) { accent = c; glowS = softGlow(c, 0.5f); invalidate() }

    override fun onDraw(c: Canvas) {
        val cx = width / 2f
        val cy = height / 2f
        val maxR = min(width, height) / 2f
        glowPaint.place(glowS, m, cx, cy, maxR * 0.55f)
        c.drawCircle(cx, cy, maxR * 0.55f, glowPaint)
        val n = 4
        for (i in 0 until n) {
            val q = if (moving) ((time / 7f) + i / n.toFloat()) % 1f else (i + 0.5f) / n
            // Fades in as it leaves the centre and out again before the edge.
            val a = sin(PI.toFloat() * q)
            ring.color = alphaOf(lighten(accent, 0.25f), a * 0.55f)
            c.drawCircle(cx, cy, maxR * (0.18f + 0.82f * q), ring)
        }
    }
}

/** A row of dots, one per time the app was opened today; they pop in one by one. */
class DotsView(private val ui: Ui) : View(ui.ctx) {
    var count = 0
    /** How many dots are drawn so far (animated from 0 up to [count]). */
    var shown = 0f
        set(v) { field = v; invalidate() }

    private var accent = Color.parseColor("#3E7CB1")
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val faint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(40, 255, 255, 255) }

    fun setAccent(c: Int) { accent = c; invalidate() }

    override fun onDraw(c: Canvas) {
        val n = min(count, MAX)
        if (n <= 0) return
        val d = ui.dp(10).toFloat()
        val gap = ui.dp(8).toFloat()
        val total = n * d + (n - 1) * gap
        var x = (width - total) / 2f + d / 2f
        val cy = height / 2f
        for (i in 0 until n) {
            val s = (shown - i).coerceIn(0f, 1f)
            c.drawCircle(x, cy, d / 2f, faint)
            if (s > 0f) {
                paint.color = alphaOf(lighten(accent, 0.2f), s)
                c.drawCircle(x, cy, d / 2f * (0.4f + 0.6f * s), paint)
            }
            x += d + gap
        }
    }

    companion object { const val MAX = 14 }
}

/**
 * The hold-to-continue ring. A glow pulses while idle, the ring fills while pressed, and a
 * burst plus a drawn check mark celebrate the end.
 */
class HoldView(private val ui: Ui) : View(ui.ctx) {
    var progress = 0f
    var holding = false
    var time = 0f
    /** Seconds since the hold completed, or -1 while it has not. */
    var doneAge = -1f
    var idlePulse = true

    private var accent = Color.parseColor("#3E7CB1")
    private val m = Matrix()
    private val sw = ui.dp(10).toFloat()
    private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
    private val track = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = sw; color = Color.argb(40, 255, 255, 255)
    }
    val arc = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = sw; strokeCap = Paint.Cap.ROUND
    }
    private val ripple = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = ui.dp(2).toFloat()
    }
    private val check = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE; strokeWidth = ui.dp(7).toFloat()
        strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND; color = Color.WHITE
    }
    private var glowS: Shader = softGlow(accent, 0.55f)
    private val oval = RectF()
    private val checkPath = Path()

    fun setAccent(c: Int) { accent = c; glowS = softGlow(c, 0.55f); buildArc(); invalidate() }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) { buildArc() }

    private fun buildArc() {
        val s = SweepGradient(width / 2f, height / 2f, accent, lighten(accent, 0.55f))
        val rot = Matrix()
        rot.setRotate(-90f, width / 2f, height / 2f)
        s.setLocalMatrix(rot)
        arc.shader = s
    }

    override fun onDraw(c: Canvas) {
        val cx = width / 2f
        val cy = height / 2f
        val r = min(width, height) / 2f - sw * 1.6f
        if (r <= 0f) return
        val done = doneAge >= 0f
        val p = if (done) 1f else progress.coerceIn(0f, 1f)

        val pulse = if (idlePulse && !holding && !done) 1f + 0.06f * sin(time * 2.2f) else 1f
        val glowR = r * (1.25f + 0.25f * p) * pulse
        glowPaint.place(glowS, m, cx, cy, glowR)
        c.drawCircle(cx, cy, glowR, glowPaint)

        // Inner disc grows and brightens with the hold.
        val dr = r * (0.70f + 0.20f * p)
        fill.color = alphaOf(accent, 0.12f + 0.5f * p)
        c.drawCircle(cx, cy, dr, fill)

        if (holding && !done) {
            for (i in 0 until 2) {
                val q = ((time * 0.9f) + i * 0.5f) % 1f
                ripple.color = alphaOf(lighten(accent, 0.3f), (1f - q) * 0.35f)
                c.drawCircle(cx, cy, r * (1.02f + 0.3f * q), ripple)
            }
        }

        oval.set(cx - r, cy - r, cx + r, cy + r)
        c.drawOval(oval, track)
        if (p > 0f) c.drawArc(oval, -90f, 360f * p, false, arc)

        if (done) {
            val q = (doneAge / 0.7f).coerceIn(0f, 1f)
            if (q < 1f) {
                ripple.color = alphaOf(Color.WHITE, (1f - q) * 0.8f)
                c.drawCircle(cx, cy, r * (1f + 0.65f * q), ripple)
            }
            // The check mark draws itself: first stroke, then the long one.
            val k = (doneAge / 0.45f).coerceIn(0f, 1f)
            val ax = cx - r * 0.30f; val ay = cy + r * 0.02f
            val bx = cx - r * 0.07f; val by = cy + r * 0.26f
            val dx = cx + r * 0.32f; val dy = cy - r * 0.22f
            checkPath.rewind()
            checkPath.moveTo(ax, ay)
            if (k < 0.4f) {
                val f = k / 0.4f
                checkPath.lineTo(ax + (bx - ax) * f, ay + (by - ay) * f)
            } else {
                val f = (k - 0.4f) / 0.6f
                checkPath.lineTo(bx, by)
                checkPath.lineTo(bx + (dx - bx) * f, by + (dy - by) * f)
            }
            c.drawPath(checkPath, check)
        }
    }
}

/**
 * Full-screen backdrop: a vertical gradient, or the user's picture (centre-cropped) under a
 * dark scrim so the text on top always stays readable.
 */
class BackdropView(private val ui: Ui) : View(ui.ctx) {
    private var top = Color.BLACK
    private var bottom = Color.BLACK
    private var bitmap: android.graphics.Bitmap? = null
    private var dim = 0.55f
    private val gradPaint = Paint()
    private val bmpPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { isFilterBitmap = true }
    private val scrim = Paint()
    private val shade = Paint()
    private val m = Matrix()

    val hasImage get() = bitmap != null

    private var fit = "fill"
    private var zoom = 1f
    private var panX = 0f
    private var panY = 0f

    /** How the picture fills the view. [zoomPercent] 100..300 and pan -100..100 apply to "custom". */
    fun setFit(mode: String, zoomPercent: Int, x: Int, y: Int) {
        fit = mode
        zoom = zoomPercent.coerceIn(100, 300) / 100f
        panX = x.coerceIn(-100, 100) / 100f
        panY = y.coerceIn(-100, 100) / 100f
        invalidate()
    }

    fun setColors(t: Int, b: Int) { top = t; bottom = b; buildShaders(); invalidate() }

    /** [dimFraction] 0..0.9 darkens the picture. Pass a null bitmap to show only the gradient. */
    fun setImage(bmp: android.graphics.Bitmap?, dimFraction: Float) {
        bitmap = bmp; dim = dimFraction; scrim.color = Color.argb((dim * 255f).toInt(), 0, 0, 0); invalidate()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) { buildShaders() }

    private fun buildShaders() {
        val h = max(1, height).toFloat()
        gradPaint.shader = android.graphics.LinearGradient(0f, 0f, 0f, h, top, bottom, Shader.TileMode.CLAMP)
        // A soft darkening toward the bottom keeps the buttons readable over any picture.
        shade.shader = android.graphics.LinearGradient(
            0f, 0f, 0f, h, Color.argb(0, 0, 0, 0), Color.argb(120, 0, 0, 0), Shader.TileMode.CLAMP)
    }

    override fun onDraw(c: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        c.drawRect(0f, 0f, w, h, gradPaint)
        val b = bitmap ?: return
        val bw = b.width.toFloat()
        val bh = b.height.toFloat()
        when (fit) {
            "stretch" -> m.setScale(w / bw, h / bh)
            "fit" -> {
                val s = min(w / bw, h / bh)
                m.setScale(s, s)
                m.postTranslate((w - bw * s) / 2f, (h - bh * s) / 2f)
            }
            else -> {
                // fill, and custom = fill then zoom in; pan -1..1 slides from one edge to the other.
                val z = if (fit == "custom") zoom else 1f
                val s = max(w / bw, h / bh) * z
                val px = if (fit == "custom") panX else 0f
                val py = if (fit == "custom") panY else 0f
                m.setScale(s, s)
                m.postTranslate(-(bw * s - w) * (px + 1f) / 2f, -(bh * s - h) * (py + 1f) / 2f)
            }
        }
        c.drawBitmap(b, m, bmpPaint)
        c.drawRect(0f, 0f, w, h, scrim)
        c.drawRect(0f, 0f, w, h, shade)
    }
}

/**
 * The pause screen's buttons. SOLID is the near-white primary pill. GHOST is an outlined pill
 * that fills from left to right while the countdown runs and lights up when it can be used.
 */
class PillButton(private val ui: Ui) : android.widget.TextView(ui.ctx) {
    enum class Kind { SOLID, GHOST }

    var kind = Kind.SOLID
        set(v) { field = v; invalidate() }
    /** SOLID: the pill colour. GHOST: the accent used for the fill. */
    var tone = Color.WHITE
        set(v) { field = v; invalidate() }
    /** GHOST: how much of the countdown has passed, 0..1. */
    var fraction = 0f
        set(v) { field = v.coerceIn(0f, 1f); invalidate() }
    /** GHOST: usable right now. */
    var lit = false
        set(v) { field = v; invalidate() }

    private val bg = Paint(Paint.ANTI_ALIAS_FLAG)
    private val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = ui.dp(1).toFloat() * 1.5f }
    private val rect = RectF()
    private val clip = Path()

    init {
        setTextSize(android.util.TypedValue.COMPLEX_UNIT_SP, 16f)
        gravity = android.view.Gravity.CENTER
        typeface = ui.semibold
        includeFontPadding = false
        isClickable = true
        isFocusable = true
        setPadding(ui.dp(16), 0, ui.dp(16), 0)
        maxLines = 1
        ellipsize = android.text.TextUtils.TruncateAt.END
    }

    override fun setPressed(pressed: Boolean) {
        super.setPressed(pressed)
        if (isEnabled) animate().scaleX(if (pressed) 0.97f else 1f).scaleY(if (pressed) 0.97f else 1f).setDuration(90).start()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        clip.rewind()
        clip.addRoundRect(0f, 0f, w.toFloat(), h.toFloat(), h / 2f, h / 2f, Path.Direction.CW)
    }

    override fun onDraw(c: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        val r = h / 2f
        if (kind == Kind.SOLID) {
            bg.color = tone
            c.drawRoundRect(0f, 0f, w, h, r, r, bg)
        } else {
            bg.color = Color.argb(16, 255, 255, 255)
            c.drawRoundRect(0f, 0f, w, h, r, r, bg)
            if (lit) {
                bg.color = alphaOf(tone, 0.30f)
                c.drawRoundRect(0f, 0f, w, h, r, r, bg)
            } else if (fraction > 0f) {
                bg.color = alphaOf(tone, 0.28f)
                val save = c.save()
                c.clipPath(clip)
                c.drawRect(0f, 0f, w * fraction, h, bg)
                c.restoreToCount(save)
            }
            line.color = Color.argb(if (lit) 190 else 60, 255, 255, 255)
            val i = line.strokeWidth / 2f
            rect.set(i, i, w - i, h - i)
            c.drawRoundRect(rect, r - i, r - i, line)
        }
        super.onDraw(c)
    }
}

/**
 * Breathing as two soft rounded shapes that trade places. A pale shape holds the guidance
 * ("Breathe in" / "Breathe out"); a dark translucent one sits behind it. On the way in the pale
 * shape rises to the top, grows, and the dark one sinks and shrinks away; on the way out they
 * come back. Everything eases slowly and the words cross-fade.
 */
class BlobsView(private val ui: Ui) : View(ui.ctx) {
    /** 0 = pale shape at the bottom (breathed out), 1 = pale shape at the top (breathed in). */
    var breath = 0f
        set(v) { field = v.coerceIn(0f, 1f); invalidate() }
    /** Seconds; used only to time the word cross-fade. */
    var time = 0f

    private var accent = Color.parseColor("#CFCBF2")
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val rect = RectF()
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        typeface = ui.regular
        textSize = 16f * ui.ctx.resources.displayMetrics.scaledDensity
    }
    private var from = ""
    private var to = ""
    private var changedAt = -10f

    fun setAccent(c: Int) { accent = c; invalidate() }

    fun setLabel(s: String) {
        if (s == to) return
        from = to
        to = s
        changedAt = time
        if (ui.reduceMotion) { from = s; invalidate() }
    }

    private fun lerp(a: Float, b: Float, t: Float) = a + (b - a) * t

    override fun onDraw(c: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        if (w <= 0f || h <= 0f) return
        val e = breath
        val baseW = min(w * 0.76f, h * 1.25f)
        val topY = h * 0.27f
        val botY = h * 0.73f

        // Dark shape: starts on top, sinks and shrinks as the pale one rises; thinnest mid-swap.
        val dw = baseW * lerp(1.0f, 0.78f, e)
        val dh = h * lerp(0.40f, 0.30f, e)
        val dy = lerp(topY, botY, e)
        val dAlpha = lerp(0.62f, 0.34f, e) - 0.14f * sin(PI.toFloat() * e)
        rect.set(w / 2f - dw / 2f, dy - dh / 2f, w / 2f + dw / 2f, dy + dh / 2f)
        paint.style = Paint.Style.FILL
        paint.color = alphaOf(darken(accent, 0.45f), dAlpha)
        c.drawRoundRect(rect, dh * 0.42f, dh * 0.42f, paint)

        // Pale shape: grows as it rises. A faint halo makes it feel lit from within.
        val lw = baseW * lerp(0.82f, 1.0f, e)
        val lh = h * lerp(0.40f, 0.50f, e)
        val ly = lerp(botY, topY, e)
        val pale = lighten(accent, 0.7f)
        for (i in 2 downTo 1) {
            val g = ui.dp(10 * i).toFloat()
            rect.set(w / 2f - lw / 2f - g, ly - lh / 2f - g, w / 2f + lw / 2f + g, ly + lh / 2f + g)
            paint.color = alphaOf(pale, 0.07f)
            c.drawRoundRect(rect, lh * 0.42f + g, lh * 0.42f + g, paint)
        }
        rect.set(w / 2f - lw / 2f, ly - lh / 2f, w / 2f + lw / 2f, ly + lh / 2f)
        paint.color = alphaOf(pale, 0.96f)
        c.drawRoundRect(rect, lh * 0.42f, lh * 0.42f, paint)

        // Words, cross-fading when the phase changes.
        val k = ((time - changedAt) / 1.1f).coerceIn(0f, 1f)
        val ink = darken(accent, 0.62f)
        val baseline = ly - (text.descent() + text.ascent()) / 2f
        // One word fades out, then the next fades in: they never overlap.
        if (k < 0.5f && from.isNotEmpty()) {
            text.color = alphaOf(ink, 1f - k * 2f)
            c.drawText(from, w / 2f, baseline, text)
        } else {
            text.color = alphaOf(ink, if (from.isEmpty()) 1f else (k - 0.5f) * 2f)
            c.drawText(to, w / 2f, baseline, text)
        }
    }
}

/**
 * Today's usage as a black capsule at the top of the screen, in the spirit of a phone's
 * "dynamic island": a thin accent outline, a small glowing dot, and two short lines.
 */
class UsageIsland(private val ui: Ui) : android.widget.LinearLayout(ui.ctx) {
    private val shape = android.graphics.drawable.GradientDrawable().apply {
        setColor(Color.BLACK)
        cornerRadius = ui.dp(40).toFloat()
    }
    private val dot = View(ui.ctx)
    private val label = ui.text(10.5f, Color.argb(150, 255, 255, 255)).apply { gravity = android.view.Gravity.START }
    private val value = ui.text(15f, Color.WHITE, bold = true).apply { gravity = android.view.Gravity.START }

    init {
        orientation = HORIZONTAL
        gravity = android.view.Gravity.CENTER_VERTICAL
        setPadding(ui.dp(18), ui.dp(7), ui.dp(22), ui.dp(7))
        background = shape
        elevation = ui.dp(6).toFloat()
        label.text = "Today's usage"
        addView(dot, LayoutParams(ui.dp(10), ui.dp(10)).apply { marginEnd = ui.dp(12) })
        val col = android.widget.LinearLayout(ui.ctx).apply {
            orientation = VERTICAL
            addView(label, LayoutParams(-2, -2))
            addView(value, LayoutParams(-2, -2).apply { topMargin = ui.dp(1) })
        }
        addView(col, LayoutParams(-2, -2))
        setAccent(Color.parseColor("#CFCBF2"))
    }

    fun setAccent(c: Int) {
        shape.setStroke(ui.dp(1), alphaOf(c, 0.5f))
        dot.background = android.graphics.drawable.GradientDrawable().apply {
            shape = android.graphics.drawable.GradientDrawable.OVAL; setColor(lighten(c, 0.3f))
        }
    }

    fun setValue(s: String) { value.text = s }

    /** Grows out of a small capsule with a little overshoot, like the real thing. */
    fun popIn() {
        animate().cancel()
        if (ui.reduceMotion) { alpha = 1f; scaleX = 1f; scaleY = 1f; translationY = 0f; return }
        pivotY = 0f
        post { pivotX = width / 2f }
        alpha = 0f; scaleX = 0.45f; scaleY = 0.7f; translationY = -ui.dp(10).toFloat()
        animate().alpha(1f).scaleX(1f).scaleY(1f).translationY(0f)
            .setStartDelay(120).setDuration(520)
            .setInterpolator(android.view.animation.OvershootInterpolator(1.1f)).start()
    }
}
