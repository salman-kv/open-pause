package com.openpause.open_pause

import android.app.Activity
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import java.util.Calendar

/**
 * The pause screen: title, a swappable middle part ([PauseModule]), Go back and Continue.
 *
 * The view tree is built once and re-used, so showing it is just one addView call (no inflation,
 * no Flutter engine start). It is first drawn as an overlay window (fast), then moved into
 * [PauseActivity] so that apps which hide overlays (banking apps) cannot hide it.
 * All methods must be called on the main thread.
 */
class OverlayController(
    private val context: Context,
    private val onContinue: (pkg: String, reason: String?) -> Unit,
    private val onGoBack: (pkg: String) -> Unit,
) {
    private val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val main = Handler(Looper.getMainLooper())
    private val ui = Ui(context)
    private val config = ConfigStore(context)
    private val events = EventStore(context)
    private val modules = PauseModules.create(ui)

    var showingFor: String? = null
        private set

    /** A pause is on screen (in the overlay window or inside [PauseActivity]). */
    private var active = false
    /** The view is currently attached to the overlay window. */
    private var inWindow = false
    private var host: Activity? = null
    private var remaining = 0
    private var module: PauseModule = modules.getValue("breathing")

    private val root = object : FrameLayout(context) {
        override fun dispatchKeyEvent(event: KeyEvent): Boolean {
            if (event.keyCode == KeyEvent.KEYCODE_BACK) {
                if (event.action == KeyEvent.ACTION_UP) goBack()
                return true
            }
            return super.dispatchKeyEvent(event)
        }
    }

    private val appLabel = ui.text(16f, Color.argb(170, 255, 255, 255))
    private val title = ui.text(30f, Color.WHITE, bold = true)
    private val middle = FrameLayout(context)
    private val continueBtn = ui.button()
    private val backBtn = ui.button()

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

        backBtn.text = "Go back"
        ui.styleButton(backBtn, Color.parseColor("#81B29A"), Color.parseColor("#0F1B2D"))
        backBtn.setOnClickListener { goBack() }

        continueBtn.setOnClickListener {
            val pkg = showingFor ?: return@setOnClickListener
            if (remaining <= 0 && module.canContinue()) {
                val result = module.result()
                dismiss(); onContinue(pkg, result)
            }
        }

        val col = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(ui.dp(32), ui.dp(64), ui.dp(32), ui.dp(40))
        }
        col.addView(appLabel, wrap())
        col.addView(title, wrap(top = ui.dp(8)))
        col.addView(middle, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        col.addView(backBtn, btnParams())
        col.addView(continueBtn, btnParams(top = ui.dp(12)))

        root.addView(col, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        root.setOnApplyWindowInsetsListener { _, insets ->
            col.setPadding(ui.dp(32), ui.dp(40) + insets.systemWindowInsetTop, ui.dp(32),
                ui.dp(32) + insets.systemWindowInsetBottom)
            insets
        }
    }

    /** @param eventTs when the OS says the app was resumed; used only for latency logging. */
    fun show(pkg: String, label: String, seconds: Int, style: String, eventTs: Long, detectedAt: Long) {
        if (active && showingFor == pkg) return
        if (active) detach()
        showingFor = pkg

        val colors = config.pauseColors()
        ui.accent = colors.accent
        root.setBackgroundColor(colors.bg)
        ui.styleButton(backBtn, colors.back, colors.bg)

        module = modules[style] ?: modules.getValue("breathing")
        remaining = module.waitSeconds(seconds)
        appLabel.text = label

        // Only the time check needs history; keep every other style free of extra work.
        val timeCheck = module.id == "timecheck"
        val env = PauseEnv(
            pkg = pkg,
            label = label,
            opensToday = if (timeCheck) events.countToday(pkg, PauseEventType.SHOWN) else 0,
            foregroundMinutes = if (timeCheck) foregroundMinutesToday(pkg) else 0,
            alternative = config.alternativeText,
            changed = { renderCountdown() },
        )
        title.text = module.title(env)
        middle.removeAllViews()
        middle.addView(module.view(), FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        module.onShow(env)
        ui.styleButton(continueBtn, Color.argb(60, 255, 255, 255), Color.WHITE)
        renderCountdown()

        val addAt = System.currentTimeMillis()
        active = true
        addToWindow()
        if (remaining > 0) main.postDelayed(tick, 1000)
        // Second layer: banking apps can hide every overlay window (HIDE_OVERLAY_WINDOWS) but
        // cannot hide another app's activity, so move the pause into a full-screen activity.
        // The overlay stays as the fast first frame and as the fallback if this launch is refused.
        startPauseActivity()

        root.viewTreeObserver.addOnPreDrawListener(object : android.view.ViewTreeObserver.OnPreDrawListener {
            override fun onPreDraw(): Boolean {
                root.viewTreeObserver.removeOnPreDrawListener(this)
                val now = System.currentTimeMillis()
                Log.i(TAG, "LATENCY pkg=$pkg style=${module.id} os_event_to_first_frame_ms=${now - eventTs} " +
                    "detect_ms=${detectedAt - eventTs} addView_to_frame_ms=${now - addAt}")
                return true
            }
        })
    }

    fun dismiss() {
        if (!active) return
        detach()
    }

    private fun foregroundMinutesToday(pkg: String): Int = try {
        val start = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val ms = usm.queryAndAggregateUsageStats(start, System.currentTimeMillis())[pkg]
            ?.totalTimeInForeground ?: 0L
        (ms / 60_000L).toInt()
    } catch (t: Throwable) { Log.w(TAG, "usage query failed", t); 0 }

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
        Log.i(TAG, "PAUSE_ACTIVITY attached for=$showingFor style=${module.id} remaining=$remaining")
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
        // Launch Home while our pause screen is still visible (this is what lets a background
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
        module.onHide()
        removeFromWindow()
        val a = host
        host = null
        (root.parent as? ViewGroup)?.removeView(root)
        a?.finish()
        active = false
        showingFor = null
    }

    private fun renderCountdown() {
        module.onTick(remaining)
        if (remaining > 0) {
            continueBtn.text = "Continue in $remaining"
            continueBtn.alpha = 0.5f
            continueBtn.isEnabled = false
        } else if (!module.canContinue()) {
            continueBtn.text = module.blockedHint()
            continueBtn.alpha = 0.5f
            continueBtn.isEnabled = false
        } else {
            continueBtn.text = "Continue to ${appLabel.text}"
            continueBtn.alpha = 1f
            continueBtn.isEnabled = true
        }
    }

    private fun wrap(top: Int = 0, bottom: Int = 0) = LinearLayout.LayoutParams(
        ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
        topMargin = top; bottomMargin = bottom
    }

    private fun btnParams(top: Int = 0) = LinearLayout.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT, ui.dp(56)).apply { topMargin = top }

    companion object { const val TAG = "OpenPause" }
}
