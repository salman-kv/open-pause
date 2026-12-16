package com.openpause.open_pause

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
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
 */
class ProtectionService : Service() {

    private lateinit var config: ConfigStore
    private lateinit var events: EventStore
    private lateinit var observer: UsageObserver
    private lateinit var overlay: OverlayController

    private val main = Handler(Looper.getMainLooper())
    private lateinit var thread: HandlerThread
    private lateinit var worker: Handler
    private var screenOn = true
    private val graceUntil = HashMap<String, Long>()

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!running) return
            if (screenOn) {
                try { observer.poll() } catch (t: Throwable) { Log.w(TAG, "poll failed", t) }
            }
            worker.postDelayed(this, POLL_MS)
        }
    }

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            when (i.action) {
                Intent.ACTION_SCREEN_OFF -> { screenOn = false; main.post { overlay.dismiss() } }
                Intent.ACTION_SCREEN_ON -> screenOn = true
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
            onGoBack = { pkg -> events.record(pkg, PauseEventType.WENT_BACK) },
        )
        controller = overlay
        observer = UsageObserver(this, ::isRealApp) { pkg, ts, detectedAt ->
            main.post { handleForeground(pkg, ts, detectedAt) }
        }
        thread = HandlerThread("pp-observer").also { it.start() }
        worker = Handler(thread.looper)
        registerReceiver(screenReceiver, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF); addAction(Intent.ACTION_SCREEN_ON)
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
            // Prime lastForeground so the app currently on screen is not treated as "just opened".
            worker.post(pollRunnable)
        }
        return START_STICKY
    }

    private fun handleForeground(pkg: String, eventTs: Long, detectedAt: Long) {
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
        if (packageManager.getLaunchIntentForPackage(pkg) != null) return true
        val home = packageManager.resolveActivity(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0
        )?.activityInfo?.packageName
        return pkg == home
    }

    private fun labelOf(pkg: String): String = try {
        packageManager.getApplicationInfo(pkg, 0).loadLabel(packageManager).toString()
    } catch (_: Exception) { pkg }

    private fun hasPermissions() =
        Settings.canDrawOverlays(this) && Permissions.hasUsageAccess(this)

    private fun startInForeground() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, "Protection status", NotificationManager.IMPORTANCE_LOW)
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val n = Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("Open Pause is on")
            .setContentText("Watching ${config.monitoredPackages.size} app(s)")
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
        private const val CHANNEL = "protection"
        private const val NOTIF_ID = 1
        private const val POLL_MS = 250L
        @Volatile var running = false

        fun start(c: Context) =
            c.startForegroundService(Intent(c, ProtectionService::class.java))

        fun stop(c: Context) { c.stopService(Intent(c, ProtectionService::class.java)) }
    }
}
