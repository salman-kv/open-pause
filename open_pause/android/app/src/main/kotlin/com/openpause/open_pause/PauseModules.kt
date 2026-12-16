package com.openpause.open_pause

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.animation.LinearInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView

/** Small helpers shared by every pause module (plain native views, no Flutter, no XML). */
class Ui(val ctx: Context) {
    fun dp(v: Int) = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), ctx.resources.displayMetrics).toInt()

    fun text(sp: Float, color: Int, bold: Boolean = false) = TextView(ctx).apply {
        setTextSize(TypedValue.COMPLEX_UNIT_SP, sp)
        setTextColor(color)
        gravity = Gravity.CENTER
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    fun button() = TextView(ctx).apply {
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
        gravity = Gravity.CENTER
        typeface = Typeface.DEFAULT_BOLD
        isClickable = true
        isFocusable = true
    }

    fun styleButton(b: TextView, bg: Int, fg: Int) {
        b.setTextColor(fg)
        b.background = GradientDrawable().apply { cornerRadius = dp(28).toFloat(); setColor(bg) }
    }

    fun dot(color: Int, alpha: Int = 200) = GradientDrawable().apply {
        shape = GradientDrawable.OVAL; setColor(color); this.alpha = alpha
    }

    /** The user's accent colour; set by [OverlayController] before each pause is shown. */
    var accent: Int = Color.parseColor("#3E7CB1")

    companion object {
        val SOFT_WHITE = Color.argb(190, 255, 255, 255)
        val FAINT_WHITE = Color.argb(40, 255, 255, 255)
    }
}

/** What a module is told when a pause starts. */
class PauseEnv(
    val pkg: String,
    val label: String,
    /** Times this app was paused today, including this one (only filled for "timecheck"). */
    val opensToday: Int,
    /** Minutes this app was in the foreground today (only filled for "timecheck"). */
    val foregroundMinutes: Int,
    val alternative: String,
    /** Call when [PauseModule.canContinue] may have changed. */
    val changed: () -> Unit,
)

/**
 * The middle part of the pause screen. [OverlayController] owns the title, countdown timer,
 * Go back / Continue buttons and the overlay-to-activity hand-over; a module only draws its
 * own view and says when Continue is allowed.
 *
 * Views are created once (in the constructor) and re-used for every pause.
 * All methods run on the main thread.
 */
interface PauseModule {
    val id: String
    fun title(env: PauseEnv): String
    fun view(): View
    fun onShow(env: PauseEnv)
    /** Called every second while waiting, and once more at 0. */
    fun onTick(remaining: Int) {}
    fun onHide() {}
    /** Seconds to wait before Continue can unlock; most modules use the user's pause length. */
    fun waitSeconds(configured: Int): Int = configured
    fun canContinue(): Boolean = true
    /** Text on the disabled Continue button after the countdown, while [canContinue] is false. */
    fun blockedHint(): String = ""
    /** Optional value stored with the CONTINUED event (stays on the device). */
    fun result(): String? = null
}

object PauseModules {
    fun create(ui: Ui): Map<String, PauseModule> = listOf(
        BreathingModule(ui), QuietModule(ui), IntentModule(ui), BoxBreathingModule(ui),
        TimeCheckModule(ui), HoldModule(ui), QuoteModule(ui), AlternativeModule(ui),
    ).associateBy { it.id }
}

// ------------------------------------------------------------------------------------------

class BreathingModule(private val ui: Ui) : PauseModule {
    override val id = "breathing"
    private val circle = View(ui.ctx).apply { background = ui.dot(ui.accent) }
    private val number = ui.text(54f, Color.WHITE, bold = true)
    private val hint = ui.text(15f, Ui.SOFT_WHITE)
    private val root = FrameLayout(ui.ctx).apply {
        addView(circle, FrameLayout.LayoutParams(ui.dp(150), ui.dp(150), Gravity.CENTER))
        addView(number, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
        addView(hint, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
            .apply { bottomMargin = ui.dp(8) })
    }
    private val anim = ValueAnimator.ofFloat(0.62f, 1f).apply {
        duration = 4000
        repeatMode = ValueAnimator.REVERSE
        repeatCount = ValueAnimator.INFINITE
        interpolator = LinearInterpolator()
        addUpdateListener { val v = it.animatedValue as Float; circle.scaleX = v; circle.scaleY = v }
        addListener(object : AnimatorListenerAdapter() {
            override fun onAnimationRepeat(a: Animator) {
                hint.text = if (hint.text == "Breathe in") "Breathe out" else "Breathe in"
            }
        })
    }

    override fun title(env: PauseEnv) = "Take a moment"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {
        circle.background = ui.dot(ui.accent)
        hint.text = "Breathe in"; anim.start()
    }
    override fun onTick(remaining: Int) { number.text = if (remaining > 0) remaining.toString() else "" }
    override fun onHide() { anim.cancel() }
}

class QuietModule(private val ui: Ui) : PauseModule {
    override val id = "quiet"
    private val number = ui.text(54f, Color.WHITE, bold = true)
    private val root = FrameLayout(ui.ctx).apply {
        addView(number, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
    }
    override fun title(env: PauseEnv) = "Pause"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {}
    override fun onTick(remaining: Int) { number.text = if (remaining > 0) remaining.toString() else "" }
}

class IntentModule(private val ui: Ui) : PauseModule {
    override val id = "intent"
    private val reasons = listOf("Message someone", "Look something up", "Relax or fun", "Just checking")
    private val buttons = reasons.map { ui.button() }
    private var chosen: String? = null
    private var changed: () -> Unit = {}
    private val root = LinearLayout(ui.ctx).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER
    }

    init {
        buttons.forEachIndexed { i, b ->
            b.text = reasons[i]
            b.setOnClickListener {
                chosen = reasons[i]
                paint()
                changed()
            }
            root.addView(b, LinearLayout.LayoutParams(-1, ui.dp(52)).apply { topMargin = ui.dp(10) })
        }
        paint()
    }

    private fun paint() = buttons.forEachIndexed { i, b ->
        if (reasons[i] == chosen) ui.styleButton(b, ui.accent, Color.WHITE)
        else ui.styleButton(b, Ui.FAINT_WHITE, Color.WHITE)
    }

    override fun title(env: PauseEnv) = "What did you come here to do?"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) { chosen = null; changed = env.changed; paint() }
    override fun canContinue() = chosen != null
    override fun blockedHint() = "Choose one to continue"
    override fun result() = chosen
}

/** In 4 s, hold 4 s, out 4 s, hold 4 s, shown as a growing and shrinking rounded square. */
class BoxBreathingModule(private val ui: Ui) : PauseModule {
    override val id = "box"
    private fun boxShape() = GradientDrawable().apply {
        cornerRadius = ui.dp(28).toFloat(); setColor(ui.accent); alpha = 200
    }
    private val box = View(ui.ctx).apply { background = boxShape() }
    private val phase = ui.text(22f, Color.WHITE, bold = true)
    private val secs = ui.text(44f, Color.WHITE, bold = true)
    private val root = FrameLayout(ui.ctx).apply {
        addView(box, FrameLayout.LayoutParams(ui.dp(170), ui.dp(170), Gravity.CENTER))
        val col = LinearLayout(ui.ctx).apply {
            orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
            addView(secs); addView(phase)
        }
        addView(col, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
    }
    private val names = arrayOf("Breathe in", "Hold", "Breathe out", "Hold")
    private val anim = ValueAnimator.ofFloat(0f, 16f).apply {
        duration = 16_000
        repeatCount = ValueAnimator.INFINITE
        interpolator = LinearInterpolator()
        addUpdateListener {
            val t = it.animatedValue as Float
            val p = (t / 4f).toInt().coerceIn(0, 3)
            val into = t - p * 4f
            val scale = when (p) {
                0 -> 0.6f + 0.4f * (into / 4f)
                1 -> 1f
                2 -> 1f - 0.4f * (into / 4f)
                else -> 0.6f
            }
            box.scaleX = scale; box.scaleY = scale
            val label = names[p]
            if (phase.text != label) phase.text = label
            val s = (4 - into.toInt()).coerceIn(1, 4).toString()
            if (secs.text != s) secs.text = s
        }
    }

    override fun title(env: PauseEnv) = "Box breathing"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) { box.background = boxShape(); anim.start() }
    override fun onHide() { anim.cancel() }
}

/** Shows how often and how long the app was used today. Pure information, then Continue. */
class TimeCheckModule(private val ui: Ui) : PauseModule {
    override val id = "timecheck"
    private val big = ui.text(72f, Color.WHITE, bold = true)
    private val cap = ui.text(18f, Ui.SOFT_WHITE)
    private val detail = ui.text(18f, Color.WHITE)
    private val root = LinearLayout(ui.ctx).apply {
        orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
        addView(big); addView(cap)
        addView(detail, LinearLayout.LayoutParams(-2, -2).apply { topMargin = ui.dp(28) })
    }
    override fun title(env: PauseEnv) = "Time check"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {
        big.text = env.opensToday.toString()
        cap.text = if (env.opensToday == 1) "time you opened ${env.label} today"
        else "times you opened ${env.label} today"
        detail.text = when {
            env.foregroundMinutes <= 0 -> "Less than a minute in the app so far"
            env.foregroundMinutes < 60 -> "${env.foregroundMinutes} min in the app so far"
            else -> "${env.foregroundMinutes / 60} h ${env.foregroundMinutes % 60} min in the app so far"
        }
    }
}

/** Press and hold a ring for 3 s. No waiting period: the hold is the pause. */
class HoldModule(private val ui: Ui) : PauseModule {
    override val id = "hold"
    private var progress = 0f           // 0..1
    private var done = false
    private var changed: () -> Unit = {}

    private val ring = object : View(ui.ctx) {
        private val track = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE; strokeWidth = ui.dp(10).toFloat(); color = Ui.FAINT_WHITE
        }
        val arc = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE; strokeWidth = ui.dp(10).toFloat(); color = ui.accent
            strokeCap = Paint.Cap.ROUND
        }
        private val r = RectF()
        override fun onDraw(c: Canvas) {
            val pad = track.strokeWidth
            r.set(pad, pad, width - pad, height - pad)
            c.drawOval(r, track)
            c.drawArc(r, -90f, 360f * progress, false, arc)
        }
    }
    private val label = ui.text(20f, Color.WHITE, bold = true)
    private val root = FrameLayout(ui.ctx).apply {
        addView(ring, FrameLayout.LayoutParams(ui.dp(190), ui.dp(190), Gravity.CENTER))
        addView(label, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
    }
    private val fill = ValueAnimator.ofFloat(0f, 1f).apply {
        duration = 3000
        interpolator = LinearInterpolator()
        addUpdateListener { progress = it.animatedValue as Float; ring.invalidate() }
        addListener(object : AnimatorListenerAdapter() {
            private var cancelled = false
            override fun onAnimationCancel(a: Animator) { cancelled = true }
            override fun onAnimationStart(a: Animator) { cancelled = false }
            override fun onAnimationEnd(a: Animator) {
                if (!cancelled) { done = true; label.text = "Done"; changed() }
            }
        })
    }

    init {
        ring.setOnTouchListener { v, e ->
            if (done) return@setOnTouchListener true
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    v.parent?.requestDisallowInterceptTouchEvent(true)
                    label.text = "Keep holding"
                    fill.start()
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    if (fill.isRunning) fill.cancel()
                    progress = 0f; ring.invalidate()
                    label.text = "Press and hold"
                }
            }
            true
        }
    }

    override fun title(env: PauseEnv) = "Hold to continue"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {
        ring.arc.color = ui.accent
        done = false; progress = 0f; ring.invalidate()
        changed = env.changed
        label.text = "Press and hold"
    }
    override fun onHide() { if (fill.isRunning) fill.cancel() }
    override fun waitSeconds(configured: Int) = 0
    override fun canContinue() = done
    override fun blockedHint() = "Hold the circle to continue"
}

class QuoteModule(private val ui: Ui) : PauseModule {
    override val id = "quote"
    private val quotes = listOf(
        "You can do anything, but not everything.",
        "What you pay attention to grows.",
        "Almost everything will work again if you unplug it for a few minutes.",
        "Don't confuse being busy with being productive.",
        "The present moment is the only time over which we have dominion.",
        "Do less, but better.",
        "Your attention is the most valuable thing you own.",
        "Rest is not idleness.",
        "Be where your feet are.",
        "Small choices, repeated, become who you are.",
        "Is this how you want to spend the next ten minutes?",
        "Nothing here is urgent. Breathe first.",
    )
    private var last = -1
    private val q = ui.text(26f, Color.WHITE).apply {
        typeface = Typeface.create(Typeface.SERIF, Typeface.ITALIC)
        setLineSpacing(0f, 1.15f)
    }
    private val root = FrameLayout(ui.ctx).apply {
        addView(q, FrameLayout.LayoutParams(-1, -2, Gravity.CENTER).apply {
            leftMargin = ui.dp(8); rightMargin = ui.dp(8)
        })
    }
    override fun title(env: PauseEnv) = "A thought"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {
        var i = quotes.indices.random()
        if (quotes.size > 1 && i == last) i = (i + 1) % quotes.size
        last = i
        q.text = "“${quotes[i]}”"
    }
}

/** Shows the user's own "do this instead" line. */
class AlternativeModule(private val ui: Ui) : PauseModule {
    override val id = "alternative"
    private val lead = ui.text(18f, Ui.SOFT_WHITE)
    private val body = ui.text(26f, Color.WHITE, bold = true).apply { setLineSpacing(0f, 1.1f) }
    private val root = LinearLayout(ui.ctx).apply {
        orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
        addView(lead)
        addView(body, LinearLayout.LayoutParams(-1, -2).apply {
            topMargin = ui.dp(16); leftMargin = ui.dp(8); rightMargin = ui.dp(8)
        })
    }
    override fun title(env: PauseEnv) = "Maybe instead"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {
        lead.text = "Before you open ${env.label}:"
        body.text = env.alternative
    }
}
