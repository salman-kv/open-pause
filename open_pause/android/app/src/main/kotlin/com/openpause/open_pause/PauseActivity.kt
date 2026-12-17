package com.openpause.open_pause

import android.app.Activity
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.os.Bundle
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher

/**
 * Full-screen host for the pause screen.
 *
 * Banking apps can call Window.setHideOverlayWindows(true), which makes Android hide every
 * TYPE_APPLICATION_OVERLAY window, ours included. They cannot hide another app's activity, so
 * the pause moves into this activity right after the overlay has shown it. It owns no state:
 * the views and countdown live in [OverlayController] and are simply re-parented here.
 */
class PauseActivity : Activity() {

    private var backCallback: Any? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val bg = ConfigStore(this).pauseColors().bg
        window.setBackgroundDrawable(ColorDrawable(bg))
        window.statusBarColor = bg
        window.navigationBarColor = bg

        // Draw under the camera cut-out and report it in the insets, so the usage capsule can be
        // placed below it (the default would either letterbox or leave the cut-out unreported).
        if (Build.VERSION.SDK_INT >= 28) {
            val attrs = window.attributes
            attrs.layoutInDisplayCutoutMode = if (Build.VERSION.SDK_INT >= 30)
                android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
            else android.view.WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            window.attributes = attrs
        }
        if (Build.VERSION.SDK_INT >= 30) window.setDecorFitsSystemWindows(false)

        // Never show up as a card in Recents (the manifest and the launch flag say so too, but
        // some phones only honour the runtime call).
        try {
            (getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager)
                .appTasks.forEach { it.setExcludeFromRecents(true) }
        } catch (_: Throwable) { }

        val c = ProtectionService.controller
        if (c == null || !c.attachToActivity(this)) { finish(); return }

        if (Build.VERSION.SDK_INT >= 33) {
            val cb = OnBackInvokedCallback { ProtectionService.controller?.requestGoBack() ?: finish() }
            backCallback = cb
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                OnBackInvokedDispatcher.PRIORITY_DEFAULT, cb)
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        val c = ProtectionService.controller
        if (c == null || !c.attachToActivity(this)) finish()
    }

    /**
     * Home or Recents. End the pause and remove this task straight away: otherwise Recents lists
     * the pause as its own card (the current task is always kept there while it is on screen).
     */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        leftByUser("leave-hint")
    }

    /**
     * Opening Recents does not always report a "leave hint" (gesture navigation on Pixel), but it
     * always pauses the activity. A pause while the screen is on and we did not ask for it means
     * the user went elsewhere. With the screen off we keep the pause for when it comes back.
     */
    override fun onPause() {
        super.onPause()
        if (isFinishing) return
        val interactive = getSystemService(android.os.PowerManager::class.java)?.isInteractive != false
        if (interactive) leftByUser("pause")
    }

    private fun leftByUser(why: String) {
        val c = ProtectionService.controller
        if (c?.showingFor != null) android.util.Log.i(ProtectionService.TAG, "PAUSE_ACTIVITY left by user ($why)")
        c?.userLeft()
        finishAndRemoveTask()
    }

    @Deprecated("Used below API 33; newer versions use OnBackInvokedCallback")
    override fun onBackPressed() {
        if (Build.VERSION.SDK_INT >= 33) return
        ProtectionService.controller?.requestGoBack() ?: finish()
    }

    override fun onDestroy() {
        if (Build.VERSION.SDK_INT >= 33) {
            (backCallback as? OnBackInvokedCallback)?.let { onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it) }
        }
        ProtectionService.controller?.activityGone(this)
        super.onDestroy()
    }
}
