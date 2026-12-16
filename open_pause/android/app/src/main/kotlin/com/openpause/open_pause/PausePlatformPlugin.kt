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
                    call.argument<String>("pauseLayout")?.let { config.pauseLayout = it }
                    call.argument<Number>("imageDim")?.let { config.imageDim = it.toInt() }
                    call.argument<Boolean>("imageBlur")?.let { config.imageBlur = it }
                    call.argument<String>("imageFit")?.let { config.imageFit = it }
                    call.argument<Number>("imageZoom")?.let { config.imageZoom = it.toInt() }
                    call.argument<Number>("imageX")?.let { config.imageX = it.toInt() }
                    call.argument<Number>("imageY")?.let { config.imageY = it.toInt() }
                    call.argument<Boolean>("showStats")?.let { config.showStats = it }
                    call.argument<String>("breathPace")?.let { config.breathPace = it }
                    call.argument<Boolean>("haptics")?.let { config.haptics = it }
                    call.argument<Boolean>("reduceMotion")?.let { config.reduceMotion = it }
                    call.argument<String>("alternativeText")?.let { config.alternativeText = it }
                    ProtectionService.controller?.refreshBackground()
                    result.success(configMap())
                }
                "setBackgroundImage" -> {
                    // Flutter hands over the picked (already downscaled) picture; keep our own copy
                    // under a new name so caches never show a stale picture.
                    val src = java.io.File(call.argument<String>("path") ?: "")
                    if (!src.isFile) {
                        result.error("bad_path", "Picture not found", null)
                    } else {
                        val old = config.backgroundImage
                        val dst = java.io.File(context.filesDir, "pause_bg_${System.currentTimeMillis()}.jpg")
                        src.copyTo(dst, overwrite = true)
                        config.backgroundImage = dst.absolutePath
                        config.pauseBackground = "image"
                        if (old.isNotEmpty()) java.io.File(old).delete()
                        ProtectionService.controller?.refreshBackground()
                        result.success(configMap())
                    }
                }
                "clearBackgroundImage" -> {
                    val old = config.backgroundImage
                    if (old.isNotEmpty()) java.io.File(old).delete()
                    config.backgroundImage = ""
                    if (config.pauseBackground == "image") config.pauseBackground = "black"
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
        "pauseLayout" to config.pauseLayout,
        "backgroundImage" to config.backgroundImage,
        "imageDim" to config.imageDim,
        "imageBlur" to config.imageBlur,
        "imageFit" to config.imageFit,
        "imageZoom" to config.imageZoom,
        "imageX" to config.imageX,
        "imageY" to config.imageY,
        "showStats" to config.showStats,
        "breathPace" to config.breathPace,
        "haptics" to config.haptics,
        "reduceMotion" to config.reduceMotion,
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
