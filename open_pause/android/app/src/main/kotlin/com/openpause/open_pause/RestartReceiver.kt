package com.openpause.open_pause

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Brings protection back after a reboot or after the app was updated/reinstalled,
 * but only if the user had it switched on. Does nothing if protection was off.
 *
 * Note: Android never restarts an app the user force-stopped until they open it again.
 */
class RestartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action != Intent.ACTION_BOOT_COMPLETED && action != Intent.ACTION_MY_PACKAGE_REPLACED) return

        val config = ConfigStore(context)
        if (!config.protectionEnabled) {
            Log.i(TAG, "RESTART action=$action skipped: protection was off")
            return
        }
        if (!Permissions.hasUsageAccess(context) || !Permissions.hasOverlay(context)) {
            // Permissions were revoked while we were not running: be honest and turn protection off.
            Log.w(TAG, "RESTART action=$action skipped: permission missing, turning protection off")
            config.protectionEnabled = false
            return
        }
        try {
            ProtectionService.start(context)
            Log.i(TAG, "RESTART action=$action service start requested")
        } catch (t: Throwable) {
            Log.w(TAG, "RESTART action=$action could not start service", t)
        }
    }

    companion object { private const val TAG = "OpenPause" }
}
