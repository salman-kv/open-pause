package com.openpause.open_pause

import android.app.AppOpsManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.os.Process
import android.provider.Settings

object Permissions {
    fun hasUsageAccess(c: Context): Boolean {
        val ops = c.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        @Suppress("DEPRECATION")
        val mode = ops.unsafeCheckOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), c.packageName)
        return mode == AppOpsManager.MODE_ALLOWED
    }

    fun hasOverlay(c: Context) = Settings.canDrawOverlays(c)

    fun notificationsEnabled(c: Context) =
        c.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    fun ignoringBatteryOptimizations(c: Context) =
        (c.getSystemService(Context.POWER_SERVICE) as PowerManager)
            .isIgnoringBatteryOptimizations(c.packageName)

    /** Opens the system screen; tries the app-specific page first, falls back to the list. */
    fun openUsageAccess(c: Context) = openWithFallback(
        c,
        Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, Uri.parse("package:${c.packageName}")),
        Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS),
    )

    fun openOverlay(c: Context) = openWithFallback(
        c,
        Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:${c.packageName}")),
        Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION),
    )

    /**
     * Shows the system's own "Let Open Pause always run in the background?" prompt for this app
     * (needs REQUEST_IGNORE_BATTERY_OPTIMIZATIONS in the manifest). If it is already allowed, or the
     * prompt cannot open, falls back to the general battery-optimisation list.
     */
    fun openBattery(c: Context) {
        val list = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
        if (ignoringBatteryOptimizations(c)) {
            openWithFallback(c, list, Intent(Settings.ACTION_SETTINGS))
            return
        }
        openWithFallback(
            c,
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${c.packageName}")),
            list,
        )
    }

    /** This app's own App info page: where "Allow restricted settings" lives for sideloaded installs. */
    fun openAppInfo(c: Context) = openWithFallback(
        c,
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:${c.packageName}")),
        Intent(Settings.ACTION_SETTINGS),
    )

    private fun openWithFallback(c: Context, primary: Intent, fallback: Intent) {
        try {
            c.startActivity(primary.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {
            c.startActivity(fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}
