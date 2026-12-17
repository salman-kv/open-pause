package com.openpause.open_pause

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.app.Activity
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowManager
import android.view.animation.LinearInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import java.io.File
import java.util.Calendar
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min

/**
 * The pause screen: a backdrop (gradient or the user's picture), a card with title, a swappable
 * middle part ([PauseModule]), today's stats, Go back and Continue.
 *
 * The view tree is built once and re-used, so showing it is just one addView call (no inflation,
 * no Flutter engine start). It is first drawn as an overlay window (fast), then moved into
 * [PauseActivity] so that apps which hide overlays (banking apps) cannot hide it.
 * All methods must be called on the main thread.
 */
class OverlayController(
    private val context: Context,
    private val onContinue: (pkg: String, reason: String?) -> Unit,
    private val onGoBack: (pkg: String, reason: String?) -> Unit,
) {
    private val wm = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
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
    private var total = 0
    private var module: PauseModule = modules.getValue("breathing")

    private var cardMode = true
    private var insetTop = 0
    private var insetBottom = 0
    private var middleHeight = 0

    private val root = object : FrameLayout(context) {
        override fun dispatchKeyEvent(event: KeyEvent): Boolean {
            if (event.keyCode == KeyEvent.KEYCODE_BACK) {
                if (event.action == KeyEvent.ACTION_UP) goBack()
                return true
            }
            return super.dispatchKeyEvent(event)
        }

        override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
            super.onSizeChanged(w, h, oldw, oldh)
            adaptMiddle(h)
        }
    }

    private val backdrop = BackdropView(ui)
    private val ambient = AmbientBackground(ui)
    private val content = FrameLayout(context)
    private val card = LinearLayout(context)
    private val cardBg = GradientDrawable().apply {
        cornerRadius = ui.dp(28).toFloat()
        setColor(Color.argb(232, 17, 17, 21))
        setStroke(ui.dp(1), Color.argb(34, 255, 255, 255))
    }

    private val appLabel = ui.text(14f, Color.argb(150, 255, 255, 255))
    private val title = ui.text(26f, Color.WHITE, bold = true)
    private val subtitle = ui.text(15f, Color.argb(170, 255, 255, 255))
    private val middle = FrameLayout(context)
    private val island = UsageIsland(ui)
    private val backBtn = PillButton(ui)
    private val continueBtn = PillButton(ui)

    private var progressAnim: ValueAnimator? = null

    // Decoded background picture, kept between pauses (decoding is done off the main thread).
    private var bgKey = ""
    private var bgBitmap: Bitmap? = null
    private var bgLoading = ""

    private val tick = object : Runnable {
        override fun run() {
            if (!active) return
            remaining--
            renderCountdown()
            if (remaining > 0) main.postDelayed(this, 1000)
        }
    }

    init {
        root.isFocusableInTouchMode = true

        backBtn.text = "Go back"
        backBtn.kind = PillButton.Kind.SOLID
        backBtn.setOnClickListener { goBack() }

        continueBtn.kind = PillButton.Kind.GHOST
        continueBtn.setOnClickListener {
            val pkg = showingFor ?: return@setOnClickListener
            if (remaining <= 0 && module.canContinue()) {
                val result = module.result()
                dismiss(); onContinue(pkg, result)
            }
        }

        card.orientation = LinearLayout.VERTICAL
        card.gravity = Gravity.CENTER_HORIZONTAL
        card.clipChildren = false


        card.addView(appLabel, wrap())
        card.addView(title, wrap(top = ui.dp(6)))
        card.addView(subtitle, wrap(top = ui.dp(6)))
        card.addView(middle, LinearLayout.LayoutParams(-1, ui.dp(260)).apply { topMargin = ui.dp(10) })
        card.addView(backBtn, btnParams(top = ui.dp(20)))
        card.addView(continueBtn, btnParams(top = ui.dp(10)))

        content.addView(card, FrameLayout.LayoutParams(-1, -2, Gravity.CENTER))
        root.addView(backdrop, FrameLayout.LayoutParams(-1, -1))
        root.addView(ambient, FrameLayout.LayoutParams(-1, -1))
        root.addView(content, FrameLayout.LayoutParams(-1, -1))
        // Today's usage: a capsule at the very top, outside the card, so it is seen first.
        root.addView(island, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.CENTER_HORIZONTAL))

        root.setOnApplyWindowInsetsListener { _, insets ->
            insetTop = safeTop(insets)
            insetBottom = insets.systemWindowInsetBottom
            applyLayout(cardMode)
            insets
        }

        // Decode the user's picture now so the first pause already has it.
        if (config.pauseBackground == "image") loadBackgroundIfNeeded()
    }

    /** @param eventTs when the OS says the app was resumed; used only for latency logging. */
    fun show(pkg: String, label: String, seconds: Int, style: String, eventTs: Long, detectedAt: Long) {
        if (active && showingFor == pkg) return
        if (active) detach()
        showingFor = pkg

        // Per-pause settings that the modules read.
        val animScale = try {
            Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
        } catch (_: Throwable) { 1f }
        ui.reduceMotion = config.reduceMotion || animScale == 0f
        ui.haptics = config.haptics
        when (config.breathPace) {
            "calm" -> { ui.inMs = 4000f; ui.outMs = 6000f }
            "deep" -> { ui.inMs = 5000f; ui.outMs = 5000f }
            else -> { ui.inMs = 4000f; ui.outMs = 4000f }
        }

        val colors = config.pauseColors()
        ui.accent = colors.accent
        root.setBackgroundColor(colors.bg)
        backdrop.setColors(colors.bgTop, colors.bg)
        applyBackgroundImage()
        ambient.setAccent(colors.accent)
        backBtn.tone = colors.back
        backBtn.setTextColor(Color.rgb(12, 12, 16))
        continueBtn.tone = lighten(colors.accent, 0.55f)

        module = modules[style] ?: modules.getValue("breathing")
        remaining = module.waitSeconds(seconds)
        total = remaining
        appLabel.text = label

        // Only the time check needs history up front; the stats row is filled in off the main thread.
        val timeCheck = module.id == "timecheck"
        val opens = if (timeCheck) events.countToday(pkg, PauseEventType.SHOWN) else 0
        val minutes = if (timeCheck) foregroundMinutesToday(pkg) else 0
        val env = PauseEnv(
            pkg = pkg,
            label = label,
            opensToday = opens,
            foregroundMinutes = minutes,
            alternative = config.alternativeText,
            totalSeconds = total,
            changed = { renderCountdown() },
            contacts = config.favContacts,
            hobbies = config.hobbies,
            ownQuotes = config.customQuotes,
            onlyOwnQuotes = config.quoteMode == "mine",
            dial = { _, number -> leave("call", dialIntent(number)) },
            leave = { reason -> leave(reason, null) },
        )
        title.text = module.title(env)
        val sub = module.subtitle(env)
        subtitle.text = sub
        subtitle.visibility = if (sub.isEmpty()) View.GONE else View.VISIBLE
        middle.removeAllViews()
        middle.addView(module.view(), FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))

        cardMode = config.pauseLayout == "card"
        applyLayout(cardMode)
        val stats = config.showStats
        island.visibility = View.GONE
        island.setAccent(colors.accent)
        if (stats) fillStats(pkg, timeCheck, minutes)

        module.onShow(env)
        continueBtn.fraction = 0f
        renderCountdown()
        startProgress()
        playEntrance()

        val addAt = System.currentTimeMillis()
        active = true
        addToWindow()
        ambient.start()
        if (remaining > 0) main.postDelayed(tick, 1000)
        // Second layer: banking apps can hide every overlay window (HIDE_OVERLAY_WINDOWS) but
        // cannot hide another app's activity, so move the pause into a full-screen activity.
        // The overlay stays as the fast first frame and as the fallback if this launch is refused.

        root.viewTreeObserver.addOnPreDrawListener(object : android.view.ViewTreeObserver.OnPreDrawListener {
            override fun onPreDraw(): Boolean {
                root.viewTreeObserver.removeOnPreDrawListener(this)
                val now = System.currentTimeMillis()
                Log.i(TAG, "LATENCY pkg=$pkg style=${module.id} os_event_to_first_frame_ms=${now - eventTs} " +
                    "detect_ms=${detectedAt - eventTs} addView_to_frame_ms=${now - addAt}")
                // The activity launch is a binder call: do it after the first frame, not before.
                // Only for apps that can hide overlays. Every other app keeps the plain overlay:
                // an activity is a task of its own and would show up as a card in Recents.
                if (canHideOverlays(pkg)) {
                    main.post { if (active && showingFor == pkg) startPauseActivity() }
                }
                return true
            }
        })
    }

    fun dismiss() {
        if (!active) return
        detach()
    }

    /** Set while we start Home or the dialer ourselves, so the activity's "user left" signal is not counted twice. */
    private var leaving = false

    /** Told when the user left the pause on their own (Home or Recents), with the paused app. */
    var onUserLeft: ((String) -> Unit)? = null

    /** The user pressed Home or Recents while the pause was up: end it now. */
    fun userLeft() {
        if (leaving) return
        val pkg = showingFor ?: return
        detach()
        onUserLeft?.invoke(pkg)
    }

    /** Re-decode the picture after the user changed it in the app (called from the plugin). */
    fun refreshBackground() {
        if (config.pauseBackground == "image") loadBackgroundIfNeeded()
    }

    // ------------------------------------------------------------------ layout

    /**
     * How far down the content must start to clear the status bar AND the camera cut-out (punch
     * hole or notch). Phones differ: some report the cut-out only through [DisplayCutout], some
     * only through the status bar height, so take the largest of every source we can read.
     */
    private fun safeTop(insets: WindowInsets): Int {
        var top = insets.systemWindowInsetTop
        if (Build.VERSION.SDK_INT >= 28) {
            insets.displayCutout?.let { dc ->
                top = maxOf(top, dc.safeInsetTop)
                // A cut-out touching the top edge (not a tall one on the side in landscape).
                val limit = (root.height.takeIf { it > 0 } ?: ctxHeight()) / 4
                for (r in dc.boundingRects) if (r.top <= 2 && r.bottom in 1..limit) top = maxOf(top, r.bottom)
            }
        }
        // Last resort when the window reports no insets at all: the system's status bar height.
        if (top == 0) {
            val id = context.resources.getIdentifier("status_bar_height", "dimen", "android")
            if (id > 0) top = context.resources.getDimensionPixelSize(id)
        }
        return top
    }

    private fun ctxHeight(): Int = context.resources.displayMetrics.heightPixels

    /** Card: a dark centred card like a dialog. Full: the same content across the whole screen. */
    private fun applyLayout(card: Boolean) {
        val side = if (card) ui.dp(20) else ui.dp(24)
        content.setPadding(side, insetTop + ui.dp(16) + (if (card) 0 else ui.dp(64)), side, insetBottom + ui.dp(16))
        (island.layoutParams as? FrameLayout.LayoutParams)?.let { it.topMargin = insetTop + ui.dp(12); island.layoutParams = it }
        this.card.background = if (card) cardBg else null
        val pad = if (card) ui.dp(24) else ui.dp(8)
        this.card.setPadding(pad, pad, pad, pad)
        val lp = FrameLayout.LayoutParams(-1, if (card) -2 else -1, if (card) Gravity.CENTER else Gravity.TOP)
        this.card.layoutParams = lp
        val mlp = LinearLayout.LayoutParams(-1, if (card) middleHeightOrDefault() else 0, if (card) 0f else 1f)
        mlp.topMargin = ui.dp(10)
        middle.layoutParams = mlp
    }

    private fun middleHeightOrDefault() = if (middleHeight > 0) middleHeight else ui.dp(260)

    /** On short screens the card's middle part shrinks so everything still fits. */
    private fun adaptMiddle(rootHeight: Int) {
        if (rootHeight <= 0) return
        val fixed = ui.dp(366) + insetTop + insetBottom
        val h = (rootHeight - fixed).coerceIn(ui.dp(170), ui.dp(280))
        if (h != middleHeight) {
            middleHeight = h
            if (cardMode) {
                val lp = middle.layoutParams as? LinearLayout.LayoutParams ?: return
                lp.height = h
                middle.layoutParams = lp
            }
        }
    }

    /** The card is there on the very first frame: speed matters more than a fade here. */
    private fun playEntrance() {
        card.animate().cancel()
        card.alpha = 1f
        card.translationY = 0f
    }

    // ------------------------------------------------------------------ background picture

    private fun applyBackgroundImage() {
        val wantImage = config.pauseBackground == "image" && config.backgroundImage.isNotEmpty()
        val dim = config.imageDim / 100f
        applyFit()
        if (wantImage && bgBitmap != null && bgKey == backgroundKey()) {
            backdrop.setImage(bgBitmap, dim)
            ambient.visibility = View.GONE
        } else {
            backdrop.setImage(null, dim)
            ambient.visibility = View.VISIBLE
            if (wantImage) loadBackgroundIfNeeded() // shows as soon as it is ready
        }
        tintCard()
    }

    private fun applyFit() = backdrop.setFit(config.imageFit, config.imageZoom, config.imageX, config.imageY)

    /** Over a picture the card is a little see-through so the picture still shows. */
    private fun tintCard() {
        cardBg.setColor(Color.argb(if (backdrop.hasImage) 178 else 232, 17, 17, 21))
    }

    private fun backgroundKey() = "${config.backgroundImage}|${config.imageBlur}"

    private fun loadBackgroundIfNeeded() {
        val path = config.backgroundImage
        if (path.isEmpty()) return
        val key = backgroundKey()
        if (bgKey == key && bgBitmap != null) return
        if (bgLoading == key) return
        bgLoading = key
        val blur = config.imageBlur
        io.execute {
            val bmp = try { decode(path, if (blur) 360 else 1280) } catch (t: Throwable) {
                Log.w(TAG, "background decode failed", t); null
            }
            main.post {
                bgLoading = ""
                if (bmp != null && key == backgroundKey()) {
                    bgBitmap = bmp
                    bgKey = key
                    // A pause is already on screen: swap the picture in.
                    if (active && config.pauseBackground == "image") {
                        applyFit()
                        backdrop.setImage(bmp, config.imageDim / 100f)
                        ambient.visibility = View.GONE
                        tintCard()
                    }
                }
            }
        }
    }

    /** Decodes [path] so its long edge is about [longEdge] px. A small bitmap scaled up looks soft. */
    private fun decode(path: String, longEdge: Int): Bitmap? {
        if (!File(path).isFile) return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        var sample = 1
        val long = max(bounds.outWidth, bounds.outHeight)
        while (long / (sample * 2) >= longEdge) sample *= 2
        val opts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.RGB_565
        }
        val bmp = BitmapFactory.decodeFile(path, opts) ?: return null
        return upright(bmp, path)
    }

    /**
     * Phone photos are often stored sideways with an EXIF "orientation" tag, and BitmapFactory
     * ignores it (Flutter's image widget does not), so a portrait photo would come out as a
     * landscape one here. Turn the pixels the way the tag says.
     */
    private fun upright(src: Bitmap, path: String): Bitmap {
        val orientation = try {
            android.media.ExifInterface(path).getAttributeInt(
                android.media.ExifInterface.TAG_ORIENTATION,
                android.media.ExifInterface.ORIENTATION_NORMAL,
            )
        } catch (_: Throwable) { android.media.ExifInterface.ORIENTATION_NORMAL }
        val m = android.graphics.Matrix()
        when (orientation) {
            android.media.ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
            android.media.ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
            android.media.ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(270f)
            android.media.ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.postScale(-1f, 1f)
            android.media.ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.postScale(1f, -1f)
            android.media.ExifInterface.ORIENTATION_TRANSPOSE -> { m.postRotate(90f); m.postScale(-1f, 1f) }
            android.media.ExifInterface.ORIENTATION_TRANSVERSE -> { m.postRotate(270f); m.postScale(-1f, 1f) }
            else -> return src
        }
        return try {
            val out = Bitmap.createBitmap(src, 0, 0, src.width, src.height, m, true)
            if (out !== src) src.recycle()
            out
        } catch (t: Throwable) { Log.w(TAG, "could not rotate background", t); src }
    }

    // ------------------------------------------------------------------ stats

    private fun fillStats(pkg: String, known: Boolean, minutes: Int) {
        if (known) { showStats(minutes); return }
        io.execute {
            val m = foregroundMinutesToday(pkg)
            main.post { if (showingFor == pkg) showStats(m) }
        }
    }

    private fun showStats(minutes: Int) {
        island.setValue(when {
            minutes <= 0 -> "< 1 min"
            minutes == 1 -> "1 min"
            minutes < 60 -> "$minutes mins"
            else -> "${minutes / 60} h ${minutes % 60} min"
        })
        if (island.visibility != View.VISIBLE) { island.visibility = View.VISIBLE; island.popIn() }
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

    // ------------------------------------------------------------------ progress

    /** Smoothly fills the Continue button over the remaining countdown. */
    private fun startProgress() {
        progressAnim?.cancel()
        if (total <= 0 || remaining <= 0) return
        val from = (total - remaining) / total.toFloat()
        if (ui.reduceMotion) return
        progressAnim = ValueAnimator.ofFloat(from, 1f).apply {
            duration = remaining * 1000L
            interpolator = LinearInterpolator()
            addUpdateListener {
                val f = it.animatedValue as Float
                continueBtn.fraction = f
            }
            start()
        }
    }

    // ------------------------------------------------------------------ window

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

    /**
     * Can [pkg] hide other apps' overlay windows? Only apps that declare one of the two
     * "hide overlay" permissions can (banking apps do). If we cannot tell, assume yes: showing the
     * pause in an activity is the safe choice, at the cost of a Recents card.
     */
    private fun canHideOverlays(pkg: String): Boolean = try {
        val pm = context.packageManager
        val holdsPermission =
            listOf("android.permission.HIDE_OVERLAY_WINDOWS", "android.permission.HIDE_NON_SYSTEM_OVERLAY_WINDOWS")
                .any { pm.checkPermission(it, pkg) == android.content.pm.PackageManager.PERMISSION_GRANTED }
        // Holding the permission is not enough: many ordinary apps (shopping, social) declare it
        // but never hide anything on their main screens. The full-screen pause is its own task and
        // shows up as a card in Recents on stock Android, so keep it for money apps, where hiding
        // overlays is the whole point of the permission.
        holdsPermission && looksFinancial(pkg)
    } catch (_: Throwable) { true }

    private fun looksFinancial(pkg: String): Boolean {
        val label = try {
            context.packageManager.getApplicationLabel(context.packageManager.getApplicationInfo(pkg, 0)).toString()
        } catch (_: Throwable) { "" }
        val text = (pkg + " " + label).lowercase()
        return FINANCE_WORDS.any { text.contains(it) }
    }

    private fun startPauseActivity() {
        try {
            context.startActivity(
                Intent(context, PauseActivity::class.java)
                    // EXCLUDE_FROM_RECENTS: the pause must never appear as its own card in Recents
                    // (some phone makers ignore the manifest attribute alone).
                    .addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION or
                            Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS
                    )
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

    private fun goBack() = leave(null, null)

    private fun dialIntent(number: String) =
        Intent(Intent.ACTION_DIAL, android.net.Uri.fromParts("tel", number, null))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    /** Close the pause and open [intent] (Home when null), recording [reason] with the event. */
    private fun leave(reason: String?, intent: Intent?) {
        val pkg = showingFor ?: return
        leaving = true
        // Launch Home while our pause screen is still visible (this is what lets a background
        // service start an activity under Android's background-launch rules).
        try {
            context.startActivity(
                intent ?: Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
        } catch (t: Throwable) { Log.w(TAG, "Could not launch Home", t) }
        detach()
        leaving = false
        onGoBack(pkg, reason)
    }

    private fun detach() {
        main.removeCallbacks(tick)
        progressAnim?.cancel()
        ambient.stop()
        module.onHide()
        removeFromWindow()
        val a = host
        host = null
        (root.parent as? ViewGroup)?.removeView(root)
        // Remove the whole task, not just the activity: a plain finish() can leave the pause as a
        // card in Recents on stock Android.
        try { a?.finishAndRemoveTask() } catch (_: Throwable) { a?.finish() }
        active = false
        showingFor = null
    }

    private fun renderCountdown() {
        module.onTick(remaining)
        if (ui.reduceMotion && total > 0) {
            val f = (total - remaining) / total.toFloat()
            continueBtn.fraction = f
        }
        if (remaining > 0) {
            continueBtn.text = "Continue in $remaining"
            continueBtn.isEnabled = false
            continueBtn.lit = false
            continueBtn.setTextColor(Color.argb(190, 255, 255, 255))
        } else if (!module.canContinue()) {
            continueBtn.text = module.blockedHint()
            continueBtn.isEnabled = false
            continueBtn.lit = false
            continueBtn.fraction = 0f
            continueBtn.setTextColor(Color.argb(150, 255, 255, 255))
        } else {
            continueBtn.text = "Continue to ${appLabel.text}"
            continueBtn.isEnabled = true
            continueBtn.lit = true
            continueBtn.setTextColor(Color.WHITE)
        }
    }

    private fun wrap(top: Int = 0, bottom: Int = 0) = LinearLayout.LayoutParams(
        ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
        topMargin = top; bottomMargin = bottom
    }

    private fun btnParams(top: Int = 0) = LinearLayout.LayoutParams(
        ViewGroup.LayoutParams.MATCH_PARENT, ui.dp(54)).apply { topMargin = top }

    companion object {
        const val TAG = "OpenPause"

        /** Words in a package name or app label that mark a money app (banks, wallets, exchanges). */
        private val FINANCE_WORDS = listOf(
            "bank", "pay", "wallet", "upi", "finance", "financ", "money", "credit", "card", "loan",
            "exchange", "invest", "trade", "broker", "crypto", "coin", "insur", "fintech", "remit",
        )
    }
}
