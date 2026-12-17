package com.openpause.app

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
     * Opens the system's battery-optimisation list, where the user picks Open Pause and sets it to
     * unrestricted. This deliberately does NOT use the one-tap ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS
     * prompt: that needs the REQUEST_IGNORE_BATTERY_OPTIMIZATIONS permission, which Google Play
     * only allows for apps that cannot work at all without it and often rejects otherwise.
     * Falls back to this app's own App info page if the list cannot open.
     */
    fun openBattery(c: Context) = openWithFallback(
        c,
        Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${c.packageName}")),
    )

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
