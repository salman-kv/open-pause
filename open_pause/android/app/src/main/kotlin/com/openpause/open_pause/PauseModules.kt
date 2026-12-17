package com.openpause.open_pause

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.SystemClock
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.PI
import kotlin.math.min
import kotlin.math.sin

/** Small helpers shared by every pause module (plain native views, no Flutter, no XML). */
class Ui(val ctx: Context) {
    fun dp(v: Int) = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), ctx.resources.displayMetrics).toInt()

    /**
     * Poppins, the same files the Flutter app bundles (Flutter keeps declared fonts under
     * flutter_assets). Falls back to the system font if they cannot be read.
     */
    private fun font(file: String, fallback: Typeface): Typeface = try {
        Typeface.createFromAsset(ctx.assets, "flutter_assets/assets/fonts/$file")
    } catch (_: Throwable) { fallback }

    val regular: Typeface = font("Poppins-Regular.ttf", Typeface.DEFAULT)
    val semibold: Typeface = font("Poppins-SemiBold.ttf", Typeface.DEFAULT_BOLD)

    fun text(sp: Float, color: Int, bold: Boolean = false) = TextView(ctx).apply {
        setTextSize(TypedValue.COMPLEX_UNIT_SP, sp)
        setTextColor(color)
        gravity = Gravity.CENTER
        includeFontPadding = false
        typeface = if (bold) semibold else regular
    }

    fun dot(color: Int, alpha: Int = 200) = GradientDrawable().apply {
        shape = GradientDrawable.OVAL; setColor(color); this.alpha = alpha
    }

    /** The user's accent colour; set by [OverlayController] before each pause is shown. */
    var accent: Int = Color.parseColor("#CFCBF2")

    /** Calm static visuals instead of continuous motion. Set per pause. */
    var reduceMotion = false
    var haptics = true
    /** Breathing phase lengths in ms (from the "pace" setting). */
    var inMs = 4000f
    var outMs = 4000f

    /** A soft tick (or, with [strong], a confirming buzz). Does nothing when haptics are off. */
    fun haptic(v: View, strong: Boolean = false) {
        if (!haptics) return
        val kind = if (strong) {
            if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.LONG_PRESS
        } else HapticFeedbackConstants.CLOCK_TICK
        v.performHapticFeedback(kind)
    }

    /** Fade-and-rise entrance. With reduced motion the view is simply shown. */
    fun enter(v: View, delay: Long = 0L, riseDp: Int = 14, duration: Long = 420L) {
        v.animate().cancel()
        if (reduceMotion) { v.alpha = 1f; v.translationY = 0f; return }
        v.alpha = 0f
        v.translationY = dp(riseDp).toFloat()
        v.animate().alpha(1f).translationY(0f).setStartDelay(delay).setDuration(duration)
            .setInterpolator(DecelerateInterpolator(1.6f)).start()
    }

    /** A tiny "tick" on a changing number so each second is felt. */
    fun tickPulse(tv: View) {
        if (reduceMotion) return
        tv.animate().cancel()
        tv.alpha = 0.45f
        tv.animate().alpha(1f).setDuration(380).start()
    }

    /** Quick horizontal shake, used for a wrong answer. */
    fun shake(v: View) {
        if (reduceMotion) return
        ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 380
            addUpdateListener {
                val p = it.animatedFraction
                v.translationX = sin(p * 6f * PI.toFloat()) * dp(8) * (1f - p)
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(a: Animator) { v.translationX = 0f }
            })
            start()
        }
    }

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
    /** Length of this pause's countdown in seconds (0 for modules that do not count down). */
    val totalSeconds: Int,
    /** Call when [PauseModule.canContinue] may have changed. */
    val changed: () -> Unit,
    /** The user's saved people (name, number), own quotes and hobbies; see [ConfigStore]. */
    val contacts: List<Pair<String, String>> = emptyList(),
    val hobbies: List<Hobby> = emptyList(),
    val ownQuotes: List<String> = emptyList(),
    val onlyOwnQuotes: Boolean = false,
    /** Open the phone dialer on [number] (the user still presses the call button) and leave the app. */
    val dial: (name: String, number: String) -> Unit = { _, _ -> },
    /** Close the pause and go Home, recording [reason] with the event. */
    val leave: (reason: String) -> Unit = {},
)

/**
 * The middle part of the pause screen. [OverlayController] owns the title, countdown timer,
 * progress bar, stats and the Go back / Continue buttons plus the overlay-to-activity hand-over;
 * a module only draws its own view and says when Continue is allowed.
 *
 * Views are created once (in the constructor) and re-used for every pause.
 * All methods run on the main thread.
 */
interface PauseModule {
    val id: String
    fun title(env: PauseEnv): String
    /** One calm line under the title; empty hides it. */
    fun subtitle(env: PauseEnv): String = ""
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
        LookAwayModule(ui), ChallengeModule(ui), CallModule(ui), HobbyModule(ui),
    ).associateBy { it.id }
}

private fun number(ui: Ui, sp: Float = 40f) = ui.text(sp, Color.WHITE, bold = true).apply {
    // A soft shadow keeps the number readable on pale accent colours.
    setShadowLayer(ui.dp(5).toFloat(), 0f, ui.dp(1).toFloat(), Color.argb(150, 0, 0, 0))
}

/** Shows "" instead of 0 and gives each new second a small pulse. */
private fun setCountdown(ui: Ui, tv: TextView, remaining: Int) {
    val s = if (remaining > 0) remaining.toString() else ""
    if (tv.text.toString() != s) { tv.text = s; if (remaining > 0) ui.tickPulse(tv) }
}

// ------------------------------------------------------------------------------------------

class BreathingModule(private val ui: Ui) : PauseModule {
    override val id = "breathing"
    private val blobs = BlobsView(ui)
    private var total = 0
    private var inPhase = true
    private val ticker = Ticker { frame(it) }
    private val root = FrameLayout(ui.ctx).apply {
        clipChildren = false
        addView(blobs, FrameLayout.LayoutParams(-1, -1))
    }

    override fun title(env: PauseEnv) = "Take a moment"
    override fun subtitle(env: PauseEnv) = "Take a slow, deep breath."
    override fun view(): View = root

    override fun onShow(env: PauseEnv) {
        total = env.totalSeconds
        blobs.setAccent(ui.accent)
        inPhase = true
        blobs.time = 0f
        blobs.setLabel("Breathe in")
        if (ui.reduceMotion) { blobs.breath = 0.8f } else { blobs.breath = 0f; ticker.start() }
        ui.enter(blobs, 0, 0, 500)
    }

    private fun frame(secs: Float) {
        val cycle = ui.inMs + ui.outMs
        val t = (secs * 1000f) % cycle
        val inhale = t < ui.inMs
        blobs.time = secs
        blobs.breath = if (inhale) easeInOut(t / ui.inMs) else 1f - easeInOut((t - ui.inMs) / ui.outMs)
        if (inhale != inPhase) { inPhase = inhale; ui.haptic(blobs) }
        blobs.setLabel(if (inhale) "Breathe in" else "Breathe out")
    }

    override fun onTick(remaining: Int) {
        if (ui.reduceMotion && total > 0) {
            // No continuous animation: the words alternate with the passing seconds instead.
            val elapsedMs = (total - remaining) * 1000f
            val inhale = elapsedMs % (ui.inMs + ui.outMs) < ui.inMs
            blobs.setLabel(if (inhale) "Breathe in" else "Breathe out")
            blobs.breath = if (inhale) 0.8f else 0.2f
        }
    }

    override fun onHide() { ticker.stop() }
}

class QuietModule(private val ui: Ui) : PauseModule {
    override val id = "quiet"
    private val ring = RingView(ui)
    private val number = number(ui, 54f)
    private var total = 1
    private val ticker = Ticker { secs ->
        ring.time = secs
        ring.progress = (1f - secs / total).coerceIn(0f, 1f)
    }
    private val root = FrameLayout(ui.ctx).apply {
        clipChildren = false
        addView(ring, FrameLayout.LayoutParams(ui.dp(200), ui.dp(200), Gravity.CENTER))
        addView(number, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
    }

    override fun title(env: PauseEnv) = "Pause"
    override fun subtitle(env: PauseEnv) = "Nothing here is urgent."
    override fun view(): View = root

    override fun onShow(env: PauseEnv) {
        total = env.totalSeconds.coerceAtLeast(1)
        ring.setAccent(ui.accent)
        ring.progress = 1f
        number.text = ""
        if (!ui.reduceMotion) ticker.start()
        ui.enter(ring, 0, 0, 500)
    }

    override fun onTick(remaining: Int) {
        setCountdown(ui, number, remaining)
        if (ui.reduceMotion) ring.progress = remaining / total.toFloat()
    }

    override fun onHide() { ticker.stop() }
}

class IntentModule(private val ui: Ui) : PauseModule {
    override val id = "intent"
    private val reasons = listOf("Message someone", "Look something up", "Relax or fun", "Just checking")
    private val buttons = reasons.map { PillButton(ui).apply { kind = PillButton.Kind.GHOST } }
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
                if (!ui.reduceMotion) {
                    b.animate().scaleX(1.04f).scaleY(1.04f).setDuration(90)
                        .withEndAction { b.animate().scaleX(1f).scaleY(1f).setDuration(140).start() }.start()
                }
                ui.haptic(b)
                changed()
            }
            root.addView(b, LinearLayout.LayoutParams(-1, ui.dp(50)).apply { topMargin = ui.dp(10) })
        }
        paint()
    }

    private fun paint() = buttons.forEachIndexed { i, b ->
        val on = reasons[i] == chosen
        b.tone = ui.accent
        b.lit = on
        b.setTextColor(if (on) Color.WHITE else Ui.SOFT_WHITE)
    }

    override fun title(env: PauseEnv) = "What brings you here?"
    override fun subtitle(env: PauseEnv) = "Decide first, then continue."
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {
        chosen = null; changed = env.changed; paint()
        buttons.forEachIndexed { i, b -> ui.enter(b, 70L * i, 12, 360) }
    }
    override fun canContinue() = chosen != null
    override fun blockedHint() = "Choose one to continue"
    override fun result() = chosen
}

/** In 4 s, hold 4 s, out 4 s, hold 4 s: a light runs round a square while a soft square swells. */
class BoxBreathingModule(private val ui: Ui) : PauseModule {
    override val id = "box"
    private val blobs = BlobsView(ui)
    private val names = arrayOf("Breathe in", "Hold", "Breathe out", "Hold")
    private var total = 0
    private var lastPhase = -1
    private val ticker = Ticker { frame(it) }
    private val root = FrameLayout(ui.ctx).apply {
        clipChildren = false
        addView(blobs, FrameLayout.LayoutParams(-1, -1))
    }

    override fun title(env: PauseEnv) = "Box breathing"
    override fun subtitle(env: PauseEnv) = "In, hold, out, hold. Four seconds each."
    override fun view(): View = root

    override fun onShow(env: PauseEnv) {
        total = env.totalSeconds
        blobs.setAccent(ui.accent)
        lastPhase = -1
        blobs.time = 0f
        setPhase(0f, 0f)
        if (ui.reduceMotion) blobs.breath = 0.5f else ticker.start()
        ui.enter(blobs, 0, 0, 500)
    }

    /** The shapes rise during "in", stay up on the first hold, sink during "out", stay down on the second. */
    private fun frame(elapsed: Float) {
        val t = elapsed % 16f
        blobs.time = elapsed
        blobs.breath = when {
            t < 4f -> easeInOut(t / 4f)
            t < 8f -> 1f
            t < 12f -> 1f - easeInOut((t - 8f) / 4f)
            else -> 0f
        }
        setPhase(t, elapsed)
    }

    private fun setPhase(t: Float, elapsed: Float) {
        val p = (t / 4f).toInt().coerceIn(0, 3)
        if (p != lastPhase) {
            lastPhase = p
            blobs.setLabel(names[p])
            if (!ui.reduceMotion && elapsed > 0.2f) ui.haptic(blobs)
        }
    }

    override fun onTick(remaining: Int) {
        if (ui.reduceMotion && total > 0) {
            val t = ((total - remaining) % 16).toFloat()
            blobs.breath = if (t < 8f) 0.8f else 0.2f
            setPhase(t, t)
        }
    }

    override fun onHide() { ticker.stop() }
}

/** Shows how often and how long the app was used today. Pure information, then Continue. */
class TimeCheckModule(private val ui: Ui) : PauseModule {
    override val id = "timecheck"
    private val big = ui.text(76f, Color.WHITE, bold = true)
    private val cap = ui.text(17f, Ui.SOFT_WHITE)
    private val dots = DotsView(ui)
    private val detail = ui.text(16f, Color.WHITE)
    private var anim: ValueAnimator? = null
    private val root = LinearLayout(ui.ctx).apply {
        orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
        addView(big); addView(cap)
        addView(dots, LinearLayout.LayoutParams(-1, ui.dp(28)).apply { topMargin = ui.dp(18) })
        addView(detail, LinearLayout.LayoutParams(-2, -2).apply { topMargin = ui.dp(14) })
    }

    override fun title(env: PauseEnv) = "Time check"
    override fun subtitle(env: PauseEnv) = "A quick look at today."
    override fun view(): View = root

    override fun onShow(env: PauseEnv) {
        val n = env.opensToday
        cap.text = if (n == 1) "time you opened ${env.label} today" else "times you opened ${env.label} today"
        detail.text = when {
            env.foregroundMinutes <= 0 -> "Less than a minute in the app so far"
            env.foregroundMinutes < 60 -> "${env.foregroundMinutes} min in the app so far"
            else -> "${env.foregroundMinutes / 60} h ${env.foregroundMinutes % 60} min in the app so far"
        }
        dots.setAccent(ui.accent)
        dots.count = n
        anim?.cancel()
        val target = min(n, DotsView.MAX).toFloat()
        if (ui.reduceMotion || n <= 0) {
            big.text = n.toString(); dots.shown = target
        } else {
            big.text = "0"; dots.shown = 0f
            anim = ValueAnimator.ofFloat(0f, 1f).apply {
                duration = 900
                interpolator = DecelerateInterpolator(1.4f)
                addUpdateListener {
                    val f = it.animatedValue as Float
                    big.text = (n * f).toInt().toString()
                    dots.shown = target * f
                }
                addListener(object : AnimatorListenerAdapter() {
                    override fun onAnimationEnd(a: Animator) { big.text = n.toString(); dots.shown = target }
                })
                start()
            }
            ui.enter(detail, 500, 8, 400)
        }
    }

    override fun onHide() { anim?.cancel() }
}

/** Press and hold a ring for 3 s. No waiting period: the hold is the pause. */
class HoldModule(private val ui: Ui) : PauseModule {
    override val id = "hold"
    private val ring = HoldView(ui)
    private val label = ui.text(17f, Color.WHITE, bold = true)
    private var done = false
    private var pressed = false
    private var pressStart = 0L
    private var doneAt = 0L
    private var lastSecs = 0f
    private var changed: () -> Unit = {}
    private val ticker = Ticker { frame(it) }
    private val root = FrameLayout(ui.ctx).apply {
        clipChildren = false
        addView(ring, FrameLayout.LayoutParams(ui.dp(210), ui.dp(210), Gravity.CENTER))
        addView(label, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER))
    }

    init {
        ring.setOnTouchListener { v, e ->
            if (done) return@setOnTouchListener true
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    v.parent?.requestDisallowInterceptTouchEvent(true)
                    pressed = true
                    pressStart = SystemClock.uptimeMillis()
                    label.text = "Keep holding"
                    ui.haptic(ring)
                    ticker.start()
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    pressed = false
                    ring.holding = false
                    label.text = "Press and hold"
                    ticker.start() // lets the ring ease back to empty
                }
            }
            true
        }
    }

    private fun frame(secs: Float) {
        val now = SystemClock.uptimeMillis()
        val dt = (secs - lastSecs).coerceIn(0f, 0.1f)
        lastSecs = secs
        ring.time = secs
        if (!done) {
            if (pressed) {
                ring.progress = ((now - pressStart) / 3000f).coerceAtMost(1f)
                if (ring.progress >= 1f) complete(now)
            } else if (ring.progress > 0f) {
                ring.progress = (ring.progress - dt * 2.5f).coerceAtLeast(0f)
            }
        }
        if (done) ring.doneAge = (now - doneAt) / 1000f
        ring.holding = pressed
        ring.invalidate()
        if (ui.reduceMotion && !pressed && ring.progress <= 0f && (!done || ring.doneAge > 1f)) ticker.stop()
    }

    private fun complete(now: Long) {
        done = true; pressed = false
        doneAt = now
        ring.progress = 1f
        label.text = ""
        ui.haptic(ring, strong = true)
        changed()
    }

    override fun title(env: PauseEnv) = "Hold to continue"
    override fun subtitle(env: PauseEnv) = "A slow press to show you mean it."
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {
        ring.setAccent(ui.accent)
        done = false; pressed = false; lastSecs = 0f
        ring.progress = 0f; ring.doneAge = -1f; ring.holding = false
        ring.idlePulse = !ui.reduceMotion
        ring.invalidate()
        changed = env.changed
        label.text = "Press and hold"
        if (!ui.reduceMotion) ticker.start()
        ui.enter(ring, 0, 0, 500)
    }
    override fun onHide() { ticker.stop(); pressed = false }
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
    private val mark = ui.text(72f, Color.WHITE).apply {
        text = "“"
        typeface = Typeface.create(Typeface.SERIF, Typeface.BOLD)
    }
    private val q = ui.text(24f, Color.WHITE).apply {
        typeface = Typeface.create(Typeface.SERIF, Typeface.ITALIC)
        setLineSpacing(0f, 1.15f)
    }
    private val line = View(ui.ctx)
    private val root = LinearLayout(ui.ctx).apply {
        orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
        addView(mark, LinearLayout.LayoutParams(-2, ui.dp(56)))
        addView(q, LinearLayout.LayoutParams(-1, -2).apply { leftMargin = ui.dp(6); rightMargin = ui.dp(6) })
        addView(line, LinearLayout.LayoutParams(ui.dp(44), ui.dp(3)).apply { topMargin = ui.dp(22) })
    }

    override fun title(env: PauseEnv) = "A thought"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {
        val pool = if (env.onlyOwnQuotes && env.ownQuotes.isNotEmpty()) env.ownQuotes else env.ownQuotes + quotes
        var i = pool.indices.random()
        if (pool.size > 1 && i == last) i = (i + 1) % pool.size
        last = i
        q.text = pool[i]
        mark.setTextColor(alphaOf(lighten(ui.accent, 0.2f), 0.55f))
        line.background = GradientDrawable().apply { cornerRadius = ui.dp(2).toFloat(); setColor(lighten(ui.accent, 0.4f)) }
        ui.enter(mark, 0, 8, 400)
        ui.enter(q, 140, 14, 520)
        line.animate().cancel()
        if (ui.reduceMotion) line.scaleX = 1f
        else { line.scaleX = 0f; line.animate().scaleX(1f).setStartDelay(420).setDuration(500).start() }
    }
}

/** Shows the user's own "do this instead" line. */
class AlternativeModule(private val ui: Ui) : PauseModule {
    override val id = "alternative"
    private val lead = ui.text(17f, Ui.SOFT_WHITE)
    private val body = ui.text(25f, Color.WHITE, bold = true).apply { setLineSpacing(0f, 1.1f) }
    private val line = View(ui.ctx)
    private val root = LinearLayout(ui.ctx).apply {
        orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
        addView(lead)
        addView(body, LinearLayout.LayoutParams(-1, -2).apply {
            topMargin = ui.dp(16); leftMargin = ui.dp(6); rightMargin = ui.dp(6)
        })
        addView(line, LinearLayout.LayoutParams(ui.dp(44), ui.dp(3)).apply { topMargin = ui.dp(22) })
    }
    override fun title(env: PauseEnv) = "Maybe instead"
    override fun view(): View = root
    override fun onShow(env: PauseEnv) {
        lead.text = "Before you open ${env.label}:"
        body.text = env.alternative
        line.background = GradientDrawable().apply { cornerRadius = ui.dp(2).toFloat(); setColor(lighten(ui.accent, 0.4f)) }
        ui.enter(lead, 0, 8, 380)
        ui.enter(body, 160, 14, 520)
        line.animate().cancel()
        if (ui.reduceMotion) line.scaleX = 1f
        else { line.scaleX = 0f; line.animate().scaleX(1f).setStartDelay(460).setDuration(500).start() }
    }
}

/** A short list of tappable rows: a round badge, a name and a small action word. */
class ActionRows(private val ui: Ui) : LinearLayout(ui.ctx) {
    class Row(
        val badge: String, val title: String, val action: String,
        val image: android.graphics.Bitmap? = null, val onTap: () -> Unit,
    )

    init { orientation = VERTICAL; gravity = Gravity.CENTER_VERTICAL }

    fun setRows(rows: List<Row>, accent: Int) {
        removeAllViews()
        rows.forEachIndexed { i, r ->
            val badge = ui.text(if (r.badge.codePointCount(0, r.badge.length) > 1) 18f else 17f, darken(accent, 0.6f), bold = true).apply {
                background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(lighten(accent, 0.55f)) }
            }
            badge.text = r.badge
            val badgeView: View = r.image?.let { bmp ->
                android.widget.ImageView(ui.ctx).apply {
                    setImageBitmap(bmp); scaleType = android.widget.ImageView.ScaleType.CENTER_CROP
                    clipToOutline = true
                    outlineProvider = object : android.view.ViewOutlineProvider() {
                        override fun getOutline(v: View, o: android.graphics.Outline) { o.setOval(0, 0, v.width, v.height) }
                    }
                }
            } ?: badge
            val name = ui.text(17f, Color.WHITE, bold = true).apply {
                gravity = Gravity.START or Gravity.CENTER_VERTICAL
                maxLines = 1; ellipsize = android.text.TextUtils.TruncateAt.END
            }
            name.text = r.title
            val action = ui.text(13f, lighten(accent, 0.35f), bold = true).apply { text = r.action }
            val row = LinearLayout(ui.ctx).apply {
                orientation = HORIZONTAL; gravity = Gravity.CENTER_VERTICAL
                setPadding(ui.dp(12), ui.dp(10), ui.dp(16), ui.dp(10))
                background = GradientDrawable().apply {
                    cornerRadius = ui.dp(22).toFloat(); setColor(Color.argb(26, 255, 255, 255))
                    setStroke(ui.dp(1), alphaOf(accent, 0.35f))
                }
                isClickable = true
                contentDescription = "${r.title}, ${r.action}"
                setOnClickListener { ui.haptic(this, strong = true); r.onTap() }
                addView(badgeView, LayoutParams(ui.dp(40), ui.dp(40)))
                addView(name, LayoutParams(0, -2, 1f).apply { leftMargin = ui.dp(14); rightMargin = ui.dp(8) })
                addView(action, LayoutParams(-2, -2))
            }
            addView(row, LayoutParams(-1, -2).apply { if (i > 0) topMargin = ui.dp(10) })
        }
    }
}

/** Offers the people the user saved; tapping one opens the phone dialer on their number. */
class CallModule(private val ui: Ui) : PauseModule {
    override val id = "call"
    private val rows = ActionRows(ui)
    override fun title(env: PauseEnv) = "Call someone"
    override fun subtitle(env: PauseEnv) = "A real voice beats a scroll."
    override fun view(): View = rows

    override fun onShow(env: PauseEnv) {
        val picks = env.contacts.shuffled().take(3)
        rows.setRows(picks.map { (name, number) ->
            val initial = name.trim().firstOrNull()?.uppercaseChar()?.toString() ?: "?"
            ActionRows.Row(initial, name, "Call") { env.dial(name, number) }
        }, ui.accent)
        ui.enter(rows, 0, 12, 420)
    }
}

/** Suggests the things the user would rather be doing; tapping one closes the pause and leaves the app. */
class HobbyModule(private val ui: Ui) : PauseModule {
    override val id = "hobby"
    private val rows = ActionRows(ui)
    override fun title(env: PauseEnv) = "Do something you love"
    override fun subtitle(env: PauseEnv) = "Instead of ${env.label}, how about\u2026"
    override fun view(): View = rows

    override fun onShow(env: PauseEnv) {
        val picks = env.hobbies.shuffled().take(3)
        rows.setRows(picks.map { h ->
            ActionRows.Row(Hobbies.emoji(h.name), h.name, "Let\u2019s go", Hobbies.photo(h.image)) {
                android.widget.Toast.makeText(ui.ctx, "Enjoy your ${h.name}", android.widget.Toast.LENGTH_SHORT).show()
                env.leave("hobby:${h.name}")
            }
        }, ui.accent)
        ui.enter(rows, 0, 12, 420)
    }
}

object Hobbies {
    private val emojis = mapOf(
        "driving" to "\uD83D\uDE97", "riding" to "\uD83C\uDFCD\uFE0F", "games" to "\uD83C\uDFAE",
        "drawing" to "\uD83C\uDFA8", "reading" to "\uD83D\uDCD6", "walking" to "\uD83D\uDEB6",
        "music" to "\uD83C\uDFB5", "cooking" to "\uD83C\uDF73", "workout" to "\uD83C\uDFCB\uFE0F",
        "meditation" to "\uD83E\uDDD8", "photography" to "\uD83D\uDCF7", "writing" to "\u270D\uFE0F",
        "stretching" to "\uD83E\uDD38", "journaling" to "\uD83D\uDCD3", "cycling" to "\uD83D\uDEB4",
        "swimming" to "\uD83C\uDFCA", "running" to "\uD83C\uDFC3", "chess" to "\u265F\uFE0F",
        "guitar" to "\uD83C\uDFB8", "singing" to "\uD83C\uDFA4", "baking" to "\uD83C\uDF6A",
        "gardening" to "\uD83C\uDF31", "podcast" to "\uD83C\uDFA7", "learn a language" to "\uD83D\uDDE3\uFE0F",
        "tidy up" to "\uD83E\uDDF9", "call a friend" to "\uD83D\uDCDE", "fresh air" to "\uD83C\uDF3F",
        "dance" to "\uD83D\uDC83", "puzzle" to "\uD83E\uDDE9", "knitting" to "\uD83E\uDDF6",
    )
    fun emoji(name: String) = emojis[name.trim().lowercase()] ?: "\u2728"

    /** The hobby's own photo as a small, upright bitmap; null when it has none or it can't be read. */
    fun photo(path: String): android.graphics.Bitmap? {
        if (path.isEmpty()) return null
        return try {
            if (!java.io.File(path).isFile) return null
            val bounds = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
            android.graphics.BitmapFactory.decodeFile(path, bounds)
            var sample = 1
            while (bounds.outWidth / (sample * 2) >= 160 && bounds.outHeight / (sample * 2) >= 160) sample *= 2
            val raw = android.graphics.BitmapFactory.decodeFile(path, android.graphics.BitmapFactory.Options().apply { inSampleSize = sample })
                ?: return null
            val rot = when (android.media.ExifInterface(path).getAttributeInt(
                android.media.ExifInterface.TAG_ORIENTATION, android.media.ExifInterface.ORIENTATION_NORMAL)) {
                android.media.ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                android.media.ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                android.media.ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
            if (rot == 0f) raw else android.graphics.Bitmap.createBitmap(
                raw, 0, 0, raw.width, raw.height, android.graphics.Matrix().apply { postRotate(rot) }, true)
        } catch (_: Throwable) { null }
    }
}


/** The 20-20-20 rest: rings drift outward like a long tunnel while the eyes rest on something far. */
class LookAwayModule(private val ui: Ui) : PauseModule {
    override val id = "lookaway"
    private val rings = RippleView(ui)
    private val number = number(ui, 48f)
    private val hint = ui.text(16f, Ui.SOFT_WHITE).apply { text = "Look at something far away" }
    private val ticker = Ticker { rings.time = it; rings.invalidate() }
    private val root = FrameLayout(ui.ctx).apply {
        clipChildren = false
        // The rings use the area above the hint so the two never overlap.
        addView(rings, FrameLayout.LayoutParams(-1, -1).apply { bottomMargin = ui.dp(36) })
        addView(number, FrameLayout.LayoutParams(-2, -2, Gravity.CENTER).apply { bottomMargin = ui.dp(36) })
        addView(hint, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
            .apply { bottomMargin = ui.dp(4) })
    }

    override fun title(env: PauseEnv) = "Look away"
    override fun subtitle(env: PauseEnv) = "Rest your eyes for 20 seconds."
    override fun view(): View = root
    override fun waitSeconds(configured: Int) = 20

    override fun onShow(env: PauseEnv) {
        rings.setAccent(ui.accent)
        rings.moving = !ui.reduceMotion
        number.text = ""
        if (ui.reduceMotion) rings.invalidate() else ticker.start()
        ui.enter(rings, 0, 0, 500)
        ui.enter(hint, 250, 8, 450)
    }
    override fun onTick(remaining: Int) = setCountdown(ui, number, remaining)
    override fun onHide() { ticker.stop() }
}

/** A quick sum with four answers: solving it is the pause. */
class ChallengeModule(private val ui: Ui) : PauseModule {
    override val id = "challenge"
    private val question = ui.text(44f, Color.WHITE, bold = true)
    private val hint = ui.text(15f, Ui.SOFT_WHITE).apply { text = "Pick the right answer" }
    private val buttons = List(4) { PillButton(ui).apply { kind = PillButton.Kind.GHOST; setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f) } }
    private val values = IntArray(4)
    private var answer = 0
    private var solved = false
    private var changed: () -> Unit = {}
    private val retry = Runnable { if (!solved) newPuzzle() }
    private val root = LinearLayout(ui.ctx).apply {
        orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER
    }

    init {
        root.addView(question)
        root.addView(hint, LinearLayout.LayoutParams(-2, -2).apply { topMargin = ui.dp(6); bottomMargin = ui.dp(14) })
        for (row in 0 until 2) {
            val r = LinearLayout(ui.ctx).apply { orientation = LinearLayout.HORIZONTAL }
            for (col in 0 until 2) {
                val i = row * 2 + col
                buttons[i].setOnClickListener { pick(i) }
                r.addView(buttons[i], LinearLayout.LayoutParams(0, ui.dp(58), 1f).apply {
                    leftMargin = ui.dp(5); rightMargin = ui.dp(5); topMargin = ui.dp(5); bottomMargin = ui.dp(5)
                })
            }
            root.addView(r, LinearLayout.LayoutParams(-1, -2))
        }
    }

    private fun newPuzzle() {
        solved = false
        val add = (0..1).random() == 0
        val a = (6..19).random()
        val b = (4..14).random()
        val text: String
        if (add) { text = "$a + $b = ?"; answer = a + b }
        else { text = "${a + b} − $b = ?"; answer = a }
        question.text = text
        val options = mutableSetOf(answer)
        val near = listOf(-10, -2, -1, 1, 2, 10).shuffled()
        for (d in near) { if (options.size == 4) break; if (answer + d > 0) options.add(answer + d) }
        var extra = 3
        while (options.size < 4) options.add(answer + extra++)
        options.shuffled().forEachIndexed { i, v ->
            values[i] = v
            buttons[i].text = v.toString()
            buttons[i].kind = PillButton.Kind.GHOST
            buttons[i].tone = ui.accent
            buttons[i].lit = false
            buttons[i].setTextColor(Color.WHITE)
            buttons[i].alpha = 1f
            buttons[i].isEnabled = true
        }
        ui.enter(question, 0, 10, 300)
        buttons.forEachIndexed { i, b -> ui.enter(b, 40L * i, 10, 300) }
    }

    private fun pick(i: Int) {
        if (solved) return
        if (values[i] == answer) {
            solved = true
            buttons[i].lit = true
            buttons.forEachIndexed { j, b -> if (j != i) b.animate().alpha(0.3f).setDuration(200).start() }
            ui.haptic(buttons[i], strong = true)
            changed()
        } else {
            buttons[i].tone = Color.rgb(229, 115, 123)
            buttons[i].lit = true
            buttons[i].setTextColor(Color.WHITE)
            ui.shake(buttons[i])
            ui.haptic(buttons[i])
            root.removeCallbacks(retry)
            root.postDelayed(retry, 650)
        }
    }

    override fun title(env: PauseEnv) = "Tiny challenge"
    override fun subtitle(env: PauseEnv) = "A quick sum to wake up your mind."
    override fun view(): View = root
    override fun onShow(env: PauseEnv) { changed = env.changed; newPuzzle() }
    override fun onHide() { root.removeCallbacks(retry) }
    override fun waitSeconds(configured: Int) = 0
    override fun canContinue() = solved
    override fun blockedHint() = "Solve it to continue"
}
