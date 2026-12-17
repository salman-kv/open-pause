package com.openpause.open_pause

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.KeyguardManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.util.Log

/**
 * Foreground service: polls for foreground-app changes and shows the pause overlay
 * when a monitored app is opened (unless it is inside its "continue" grace window).
 *
 * Battery: the poll only runs while the screen is on (the loop is stopped completely, not just
 * skipped, when it turns off), runs fast only where an app is about to be opened (the home
 * screen), slows down when nothing has changed for a while or the phone is still locked, and
 * answers "is this a real app?" from a cache.
 */
class ProtectionService : Service() {

    private lateinit var config: ConfigStore
    private lateinit var events: EventStore
    private lateinit var observer: UsageObserver
    private lateinit var overlay: OverlayController

    private val main = Handler(Looper.getMainLooper())
    private lateinit var thread: HandlerThread
    private lateinit var worker: Handler
    @Volatile private var screenOn = true
    @Volatile private var locked = false
    private val keyguard by lazy { getSystemService(KeyguardManager::class.java) }
    private val realAppCache = HashMap<String, Boolean>()
    private var homePkg: String? = null
    private var homePkgAt = 0L
    private val graceUntil = HashMap<String, Long>()

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!running || !screenOn) return // screen off: the loop simply ends
            try { observer.poll() } catch (t: Throwable) { Log.w(TAG, "poll failed", t) }
            worker.postDelayed(this, nextDelay())
        }
    }

    /** How long to wait before the next poll. Fast where a launch is likely, slow when idle. */
    private fun nextDelay(): Long {
        if (locked) return LOCKED_MS
        val fg = observer.lastForeground
        if (fg != null && fg == homePackage()) return HOME_MS
        val idle = System.currentTimeMillis() - observer.lastChangeAt
        return if (idle > IDLE_AFTER_MS) IDLE_MS else NORMAL_MS
    }

    private fun startPolling() {
        worker.removeCallbacks(pollRunnable)
        worker.post(pollRunnable)
    }

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            when (i.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    screenOn = false
                    worker.removeCallbacks(pollRunnable)
                    main.post { overlay.dismiss() }
                }
                Intent.ACTION_SCREEN_ON -> {
                    screenOn = true
                    locked = keyguard?.isKeyguardLocked == true
                    if (running) startPolling()
                }
                Intent.ACTION_USER_PRESENT -> {
                    locked = false
                    if (running && screenOn) startPolling()
                }
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        config = ConfigStore(this)
        events = EventStore(this)
        overlay = OverlayController(
            this,
            onContinue = { pkg, reason ->
                events.record(pkg, PauseEventType.CONTINUED, reason)
                graceUntil[pkg] = System.currentTimeMillis() + config.graceSeconds * 1000L
            },
            onGoBack = { pkg, reason -> events.record(pkg, PauseEventType.WENT_BACK, reason) },
        )
        overlay.onUserLeft = { pkg ->
            events.record(pkg, PauseEventType.DISMISSED)
            // Returning to this app from Recents must pause it again.
            observer.forgetForeground()
        }
        controller = overlay
        observer = UsageObserver(this, ::isRealApp, isHome = { it == homePackage() }) { pkg, ts, detectedAt ->
            main.post { handleForeground(pkg, ts, detectedAt) }
        }
        thread = HandlerThread("pp-observer").also { it.start() }
        worker = Handler(thread.looper)
        registerReceiver(screenReceiver, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF); addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_USER_PRESENT)
        })
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Restarted by the system (null intent) or started by the app: both need permissions.
        if (!hasPermissions()) {
            Log.w(TAG, "Missing permissions; stopping")
            config.protectionEnabled = false
            stopSelf()
            return START_NOT_STICKY
        }
        startInForeground()
        if (!running) {
            running = true
            observer.reset()
            screenOn = getSystemService(android.os.PowerManager::class.java)?.isInteractive != false
            locked = keyguard?.isKeyguardLocked == true
            if (screenOn) startPolling()
        }
        return START_STICKY
    }

    private fun handleForeground(pkg: String, eventTs: Long, detectedAt: Long) {
        Log.i(TAG, "FOREGROUND pkg=$pkg showing=${overlay.showingFor}")
        if (pkg == packageName) {
            // Our own app is never paused. While a pause is on screen, our own PauseActivity
            // coming to the front is part of it, so leave it alone.
            if (overlay.showingFor == null) overlay.dismiss()
            return
        }
        val showing = overlay.showingFor
        if (showing != null && showing != pkg) {
            events.record(showing, PauseEventType.DISMISSED)
            overlay.dismiss()
        }
        if (pkg !in config.monitoredPackages) return
        val grace = graceUntil[pkg] ?: 0L
        if (System.currentTimeMillis() < grace) return
        if (overlay.showingFor == pkg) return
        if (!Settings.canDrawOverlays(this)) return
        events.record(pkg, PauseEventType.SHOWN)
        overlay.show(pkg, labelOf(pkg), config.pauseSeconds, config.pickStyle(), eventTs, detectedAt)
    }

    /**
     * A "real" app is one the user could have opened on purpose: it has a launcher entry
     * (visible to us via the <queries> LAUNCHER intent) or it is the home launcher.
     * Everything else (permission dialogs, share sheet, system pickers) is transient UI shown
     * on top of an app and must not dismiss or re-trigger the pause.
     */
    private fun isRealApp(pkg: String): Boolean {
        if (pkg == packageName) return true
        // Asking the package manager is a binder call; an app's answer does not change, so cache it.
        realAppCache[pkg]?.let { return it }
        val real = packageManager.getLaunchIntentForPackage(pkg) != null || pkg == homePackage()
        if (realAppCache.size > 300) realAppCache.clear()
        realAppCache[pkg] = real
        return real
    }

    /** The package of the home launcher, looked up at most once every five minutes. */
    private fun homePackage(): String? {
        val now = System.currentTimeMillis()
        if (homePkgAt == 0L || now - homePkgAt > 5 * 60_000L) {
            homePkg = packageManager.resolveActivity(
                Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0
            )?.activityInfo?.packageName
            homePkgAt = now
        }
        return homePkg
    }

    private fun labelOf(pkg: String): String = try {
        packageManager.getApplicationInfo(pkg, 0).loadLabel(packageManager).toString()
    } catch (_: Exception) { pkg }

    private fun hasPermissions() =
        Settings.canDrawOverlays(this) && Permissions.hasUsageAccess(this)

    private fun startInForeground() {
        val nm = getSystemService(NotificationManager::class.java)
        // A channel's importance cannot be changed by the app once created, so use a new one.
        nm.deleteNotificationChannel(OLD_CHANNEL)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, "Protection status", NotificationManager.IMPORTANCE_MIN).apply {
                description = "Required by Android while Open Pause is on. Safe to turn off in system settings."
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_SECRET
            }
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val n = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_pause)
            .setContentTitle("Open Pause")
            .setShowWhen(false)
            .setVisibility(Notification.VISIBILITY_SECRET)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setContentIntent(open)
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIF_ID, n)
        }
    }

    override fun onDestroy() {
        running = false
        worker.removeCallbacksAndMessages(null)
        thread.quitSafely()
        try { unregisterReceiver(screenReceiver) } catch (_: Exception) {}
        main.post { overlay.dismiss() }
        controller = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        const val TAG = "OpenPause"
        /** The live pause controller; used by [PauseActivity]. Main thread only. */
        @Volatile var controller: OverlayController? = null
        private const val CHANNEL = "protection_quiet"
        private const val OLD_CHANNEL = "protection"
        private const val NOTIF_ID = 1
        // Poll intervals (ms). Home screen is where apps get opened, so it is the fast one.
        private const val HOME_MS = 100L
        private const val NORMAL_MS = 200L
        private const val IDLE_MS = 400L
        private const val LOCKED_MS = 800L
        private const val IDLE_AFTER_MS = 20_000L
        @Volatile var running = false

        fun start(c: Context) =
            c.startForegroundService(Intent(c, ProtectionService::class.java))

        fun stop(c: Context) { c.stopService(Intent(c, ProtectionService::class.java)) }
    }
}
