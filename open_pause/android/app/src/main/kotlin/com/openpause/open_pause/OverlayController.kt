package com.openpause.open_pause

import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.animation.LinearInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView

/**
 * Full-screen pause surface drawn with plain native views.
 *
 * The view tree is built once and re-used, so showing it is just one addView call
 * (no inflation, no Flutter engine start). All methods must be called on the main thread.
 */
class OverlayController(
    private val context: Context,
    private val onContinue: (pkg: String, reason: String?) -> Unit,
    private val onGoBack: (pkg: String) -> Unit,
) {
    private val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val main = Handler(Looper.getMainLooper())

    var showingFor: String? = null
        private set

    /** A pause is on screen (in the overlay window or inside [PauseActivity]). */
    private var active = false
    /** The view is currently attached to the overlay window. */
    private var inWindow = false
    private var host: Activity? = null
    private var remaining = 0
    private var firstFrameLogTs: Long = 0L

    private val root = object : FrameLayout(context) {
        override fun dispatchKeyEvent(event: KeyEvent): Boolean {
            if (event.keyCode == KeyEvent.KEYCODE_BACK) {
                if (event.action == KeyEvent.ACTION_UP) goBack()
                return true
            }
            return super.dispatchKeyEvent(event)
        }
    }

    private val appLabel = text(16f, Color.argb(170, 255, 255, 255))
    private val title = text(30f, Color.WHITE, bold = true)
    private val breathHint = text(15f, Color.argb(190, 255, 255, 255))
    private val countdown = text(54f, Color.WHITE, bold = true)
    private val circle = View(context)
    private val continueBtn = button()
    private val backBtn = button()

    private var style = "breathing"
    private var chosenReason: String? = null
    private val reasons = listOf("Message someone", "Look something up", "Relax or fun", "Just checking")
    private val reasonViews = reasons.map { button() }
    private val reasonRow = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER
    }

    private fun canContinue() = style != "intent" || chosenReason != null

    private val breathAnim = ValueAnimator.ofFloat(0.62f, 1f).apply {
        duration = 4000
        repeatMode = ValueAnimator.REVERSE
        repeatCount = ValueAnimator.INFINITE
        interpolator = LinearInterpolator()
        addUpdateListener {
            val v = it.animatedValue as Float
            circle.scaleX = v; circle.scaleY = v
        }
        addListener(object : android.animation.AnimatorListenerAdapter() {
            override fun onAnimationRepeat(a: android.animation.Animator) {
                breathHint.text = if (breathHint.text == "Breathe in") "Breathe out" else "Breathe in"
            }
        })
    }

    private val tick = object : Runnable {
        override fun run() {
            if (!active) return
            remaining--
            renderCountdown()
            if (remaining > 0) main.postDelayed(this, 1000)
        }
    }

    init {
        root.setBackgroundColor(Color.parseColor("#0F1B2D"))
        root.isFocusableInTouchMode = true

        circle.background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.parseColor("#3E7CB1"))
            alpha = 200
        }
        val size = dp(150)

        backBtn.text = "Go back"
        styleButton(backBtn, Color.parseColor("#81B29A"), Color.parseColor("#0F1B2D"))
        backBtn.setOnClickListener { goBack() }

        continueBtn.setOnClickListener {
            val pkg = showingFor ?: return@setOnClickListener
            if (remaining <= 0 && canContinue()) {
                val reason = chosenReason
                dismiss(); onContinue(pkg, reason)
            }
        }

        reasonViews.forEachIndexed { i, v ->
            v.text = reasons[i]
            styleButton(v, Color.argb(40, 255, 255, 255), Color.WHITE)
            v.setOnClickListener {
                chosenReason = reasons[i]
                reasonViews.forEachIndexed { j, o ->
                    if (j == i) styleButton(o, Color.parseColor("#3E7CB1"), Color.WHITE)
                    else styleButton(o, Color.argb(40, 255, 255, 255), Color.WHITE)
                }
                renderCountdown()
            }
            reasonRow.addView(v, LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, dp(52)).apply { topMargin = dp(10) })
        }

        val col = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(32), dp(64), dp(32), dp(40))
        }
        col.addView(appLabel, wrap())
        col.addView(title, wrap(top = dp(8)))
        val circleHolder = FrameLayout(context)
        circleHolder.addView(circle, FrameLayout.LayoutParams(size, size, Gravity.CENTER))
        circleHolder.addView(reasonRow, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        circleHolder.addView(countdown, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        col.addView(circleHolder, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        col.addView(breathHint, wrap(bottom = dp(24)))
        col.addView(backBtn, btnParams())
        col.addView(continueBtn, btnParams(top = dp(12)))

        root.addView(col, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.setOnApplyWindowInsetsListener { _, insets ->
            col.setPadding(dp(32), dp(40) + insets.systemWindowInsetTop, dp(32),
                dp(32) + insets.systemWindowInsetBottom)
            insets
        }
    }

    /** @param eventTs when the OS says the app was resumed; used only for latency logging. */
    fun show(pkg: String, label: String, seconds: Int, style: String, eventTs: Long, detectedAt: Long) {
        if (active && showingFor == pkg) return
        if (active) detach()
        showingFor = pkg
        remaining = seconds
        this.style = style
        chosenReason = null
        appLabel.text = label
        title.text = when (style) {
            "intent" -> "What did you come here to do?"
            "quiet" -> "Pause"
            else -> "Take a moment"
        }
        val breathing = style == "breathing"
        circle.visibility = if (breathing) View.VISIBLE else View.GONE
        breathHint.visibility = if (breathing) View.VISIBLE else View.INVISIBLE
        reasonRow.visibility = if (style == "intent") View.VISIBLE else View.GONE
        reasonViews.forEach { styleButton(it, Color.argb(40, 255, 255, 255), Color.WHITE) }
        breathHint.text = "Breathe in"
        styleButton(continueBtn, Color.argb(60, 255, 255, 255), Color.WHITE)
        renderCountdown()

        val addAt = System.currentTimeMillis()
        active = true
        addToWindow()
        if (breathing) breathAnim.start()
        main.postDelayed(tick, 1000)
        // Second layer: banking apps can hide every overlay window (HIDE_OVERLAY_WINDOWS) but
        // cannot hide another app's activity, so move the pause into a full-screen activity.
        // The overlay stays as the fast first frame and as the fallback if this launch is refused.
        startPauseActivity()

        root.viewTreeObserver.addOnPreDrawListener(object : android.view.ViewTreeObserver.OnPreDrawListener {
            override fun onPreDraw(): Boolean {
                root.viewTreeObserver.removeOnPreDrawListener(this)
                val now = System.currentTimeMillis()
                Log.i(TAG, "LATENCY pkg=$pkg os_event_to_first_frame_ms=${now - eventTs} " +
                    "detect_ms=${detectedAt - eventTs} addView_to_frame_ms=${now - addAt}")
                return true
            }
        })
    }

    fun dismiss() {
        if (!active) return
        detach()
    }

    private fun addToWindow() {
        val lp = WindowManager.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.OPAQUE,
        ).apply {
            layoutInDisplayCutoutMode = if (Build.VERSION.SDK_INT >= 30)
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
            else WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            // Cover the navigation bar area too (default would fit inside it).
            if (Build.VERSION.SDK_INT >= 30) fitInsetsTypes = 0
            title = "OpenPauseOverlay"
        }
        (root.parent as? ViewGroup)?.removeView(root)
        wm.addView(root, lp)
        inWindow = true
        root.requestFocus()
    }

    private fun removeFromWindow() {
        if (!inWindow) return
        try { wm.removeViewImmediate(root) } catch (_: Throwable) {}
        inWindow = false
    }

    private fun startPauseActivity() {
        try {
            context.startActivity(
                Intent(context, PauseActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
            )
        } catch (t: Throwable) { Log.w(TAG, "Pause activity launch refused; overlay only", t) }
    }

    /** Called by [PauseActivity]: move the (already running) pause screen into the activity. */
    fun attachToActivity(a: Activity): Boolean {
        if (!active) return false
        removeFromWindow()
        (root.parent as? ViewGroup)?.removeView(root)
        host = a
        a.setContentView(root)
        root.requestFocus()
        Log.i(TAG, "PAUSE_ACTIVITY attached for=$showingFor remaining=$remaining")
        return true
    }

    /** Called when [PauseActivity] is destroyed without us asking (e.g. killed by the system). */
    fun activityGone(a: Activity) {
        if (host !== a) return
        host = null
        (root.parent as? ViewGroup)?.removeView(root)
        if (active) {
            try { addToWindow() } catch (t: Throwable) { Log.w(TAG, "overlay re-add failed", t) }
        }
    }

    fun requestGoBack() = goBack()

    private fun goBack() {
        val pkg = showingFor ?: return
        // Launch Home while our overlay is still visible (this is what lets a background
        // service start an activity under Android's background-launch rules).
        try {
            context.startActivity(
                Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (t: Throwable) { Log.w(TAG, "Could not launch Home", t) }
        detach()
        onGoBack(pkg)
    }

    private fun detach() {
        main.removeCallbacks(tick)
        breathAnim.cancel()
        removeFromWindow()
        val a = host
        host = null
        (root.parent as? ViewGroup)?.removeView(root)
        a?.finish()
        active = false
        showingFor = null
    }

    private fun renderCountdown() {
        if (remaining > 0) {
            // The big number sits where the options go in the "intent" style, so hide it there.
            countdown.text = if (style == "intent") "" else remaining.toString()
            continueBtn.text = "Continue in $remaining"
            continueBtn.alpha = 0.5f
            continueBtn.isEnabled = false
        } else if (!canContinue()) {
            countdown.text = ""
            continueBtn.text = "Choose one to continue"
            continueBtn.alpha = 0.5f
            continueBtn.isEnabled = false
        } else {
            countdown.text = ""
            continueBtn.text = "Continue to ${appLabel.text}"
            continueBtn.alpha = 1f
            continueBtn.isEnabled = true
        }
    }

    // ---- view helpers ----
    private fun dp(v: Int) = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), context.resources.displayMetrics).toInt()

    private fun text(sp: Float, color: Int, bold: Boolean = false) = TextView(context).apply {
        setTextSize(TypedValue.COMPLEX_UNIT_SP, sp)
        setTextColor(color)
        gravity = Gravity.CENTER
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    private fun button() = TextView(context).apply {
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
        gravity = Gravity.CENTER
        typeface = Typeface.DEFAULT_BOLD
        isClickable = true
        isFocusable = true
    }

    private fun styleButton(b: TextView, bg: Int, fg: Int) {
        b.setTextColor(fg)
        b.background = GradientDrawable().apply { cornerRadius = dp(28).toFloat(); setColor(bg) }
    }

    private fun wrap(top: Int = 0, bottom: Int = 0) = LinearLayout.LayoutParams(
        ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
        topMargin = top; bottomMargin = bottom
    }

    private fun btnParams(top: Int = 0) = LinearLayout.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT, dp(56)).apply { topMargin = top }

    companion object { const val TAG = "OpenPause" }
}
