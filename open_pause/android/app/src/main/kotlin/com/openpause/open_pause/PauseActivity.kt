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
