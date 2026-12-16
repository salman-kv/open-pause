package com.openpause.open_pause

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/** Typed bridge between Flutter and the Android enforcement layer. */
class PausePlatformPlugin(
    messenger: BinaryMessenger,
    private val context: Context,
    private val activityProvider: () -> Activity?,
) : MethodChannel.MethodCallHandler {

    private val config = ConfigStore(context)
    private val events = EventStore(context)
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    init { MethodChannel(messenger, CHANNEL).setMethodCallHandler(this) }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "getPermissionStatus" -> result.success(mapOf(
                    "usageAccess" to Permissions.hasUsageAccess(context),
                    "overlay" to Permissions.hasOverlay(context),
                    "notifications" to Permissions.notificationsEnabled(context),
                    "batteryUnrestricted" to Permissions.ignoringBatteryOptimizations(context),
                ))
                "openUsageAccessSettings" -> { Permissions.openUsageAccess(context); result.success(null) }
                "openOverlaySettings" -> { Permissions.openOverlay(context); result.success(null) }
                "openBatterySettings" -> { Permissions.openBattery(context); result.success(null) }
                "requestNotifications" -> {
                    val a = activityProvider()
                    if (Build.VERSION.SDK_INT >= 33 && a != null) {
                        a.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
                    }
                    result.success(null)
                }
                "getInstalledApps" -> io.execute {
                    val apps = loadInstalledApps()
                    main.post { result.success(apps) }
                }
                "getConfig" -> result.success(configMap())
                "saveConfig" -> {
                    @Suppress("UNCHECKED_CAST")
                    (call.argument<List<String>>("monitored"))?.let { config.monitoredPackages = it.toSet() }
                    call.argument<Int>("pauseSeconds")?.let { config.pauseSeconds = it }
                    call.argument<Int>("graceSeconds")?.let { config.graceSeconds = it }
                    call.argument<String>("pauseStyle")?.let { config.pauseStyle = it; config.pauseStyles = listOf(it) }
                    @Suppress("UNCHECKED_CAST")
                    (call.argument<List<String>>("pauseStyles"))?.let { config.pauseStyles = it }
                    call.argument<Number>("accentColor")?.let { config.accentColor = it.toInt() }
                    call.argument<String>("pauseBackground")?.let { config.pauseBackground = it }
                    call.argument<String>("themeMode")?.let { config.themeMode = it }
                    call.argument<String>("alternativeText")?.let { config.alternativeText = it }
                    result.success(configMap())
                }
                "startProtection" -> {
                    if (!Permissions.hasUsageAccess(context) || !Permissions.hasOverlay(context)) {
                        result.error("missing_permissions",
                            "Usage Access and Display-over-apps permissions are required.", null)
                    } else {
                        config.protectionEnabled = true
                        ProtectionService.start(context)
                        result.success(true)
                    }
                }
                "stopProtection" -> {
                    config.protectionEnabled = false
                    ProtectionService.stop(context)
                    result.success(false)
                }
                "isProtectionRunning" -> result.success(ProtectionService.running)
                "getTodayStats" -> result.success(events.todayStats())
                "clearData" -> { events.clear(); result.success(null) }
                else -> result.notImplemented()
            }
        } catch (t: Throwable) {
            result.error("native_error", t.message, null)
        }
    }

    private fun configMap() = mapOf(
        "monitored" to config.monitoredPackages.toList(),
        "pauseSeconds" to config.pauseSeconds,
        "graceSeconds" to config.graceSeconds,
        "pauseStyle" to config.pauseStyle,
        "pauseStyles" to config.pauseStyles,
        "accentColor" to config.accentColor,
        "pauseBackground" to config.pauseBackground,
        "themeMode" to config.themeMode,
        "alternativeText" to config.alternativeText,
        "protectionEnabled" to config.protectionEnabled,
    )

    private fun loadInstalledApps(): List<Map<String, Any>> {
        val pm = context.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(launcher, 0)
            .asSequence()
            .map { it.activityInfo.packageName to it }
            .filter { it.first != context.packageName && it.first !in NotPausable.packages }
            .distinctBy { it.first }
            .map { (pkg, ri) ->
                mapOf(
                    "package" to pkg,
                    "label" to ri.loadLabel(pm).toString(),
                    "icon" to iconPng(ri.loadIcon(pm)),
                )
            }
            .sortedBy { (it["label"] as String).lowercase() }
            .toList()
    }

    private fun iconPng(d: android.graphics.drawable.Drawable): String {
        val size = 96
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        d.setBounds(0, 0, size, size)
        d.draw(c)
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
        bmp.recycle()
        return Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
    }

    companion object { const val CHANNEL = "openpause/platform" }
}
