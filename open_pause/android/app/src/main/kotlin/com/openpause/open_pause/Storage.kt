package com.openpause.open_pause

import android.content.Context
import org.json.JSONObject
import java.io.File
import java.util.Calendar

/** Small local-only configuration store. Readable from the service without Flutter running. */
class ConfigStore(context: Context) {
    private val prefs = context.applicationContext
        .getSharedPreferences("open_pause_config", Context.MODE_PRIVATE)

    /** Never includes apps that hide third-party overlays (see [NotPausable]). */
    var monitoredPackages: Set<String>
        get() = (prefs.getStringSet("monitored", emptySet()) ?: emptySet()) - NotPausable.packages
        set(value) = prefs.edit().putStringSet("monitored", HashSet(value - NotPausable.packages)).apply()

    /** The user's own "do this instead" line for the "alternative" pause style. */
    var alternativeText: String
        get() = prefs.getString("alternativeText", DEFAULT_ALTERNATIVE)?.takeIf { it.isNotBlank() }
            ?: DEFAULT_ALTERNATIVE
        set(value) = prefs.edit().putString("alternativeText", value.trim().take(140)).apply()

    /** One of [PauseStyles.all]; "breathing" is the default. */
    var pauseStyle: String
        get() = prefs.getString("pauseStyle", "breathing")?.takeIf { it in PauseStyles.all } ?: "breathing"
        set(value) = prefs.edit().putString("pauseStyle", if (value in PauseStyles.all) value else "breathing").apply()

    /**
     * Styles to rotate through. One entry = always that style; several = a random one each
     * pause (never the same twice in a row). Kept in step with [pauseStyle] (the first entry).
     */
    var pauseStyles: List<String>
        get() {
            val raw = prefs.getString("pauseStyles", null)
            val list = raw?.split(',')?.filter { it in PauseStyles.all }?.distinct()
            return if (list.isNullOrEmpty()) listOf(pauseStyle) else list
        }
        set(value) {
            val clean = value.filter { it in PauseStyles.all }.distinct().ifEmpty { listOf("breathing") }
            prefs.edit().putString("pauseStyles", clean.joinToString(",")).putString("pauseStyle", clean.first()).apply()
        }

    private var lastPicked: String? = null

    /** The style for the next pause: random among [pauseStyles], avoiding an immediate repeat. */
    fun pickStyle(): String {
        val all = pauseStyles
        if (all.size == 1) return all.first()
        val choices = all.filter { it != lastPicked }.ifEmpty { all }
        return choices.random().also { lastPicked = it }
    }

    /** Accent colour (ARGB int) used by the app and the pause screen. */
    var accentColor: Int
        get() = prefs.getInt("accentColor", DEFAULT_ACCENT)
        set(value) = prefs.edit().putInt("accentColor", value or (0xFF shl 24)).apply()

    /** Pause screen background: "navy", "tinted" (dark shade of the accent) or "black". */
    var pauseBackground: String
        get() = prefs.getString("pauseBackground", "navy")?.takeIf { it in BACKGROUNDS } ?: "navy"
        set(value) = prefs.edit().putString("pauseBackground", if (value in BACKGROUNDS) value else "navy").apply()

    /** App theme: "system", "light" or "dark" (only the Flutter app uses this). */
    var themeMode: String
        get() = prefs.getString("themeMode", "system")?.takeIf { it in setOf("system", "light", "dark") } ?: "system"
        set(value) = prefs.edit().putString("themeMode", if (value in setOf("system", "light", "dark")) value else "system").apply()

    var pauseSeconds: Int
        get() = prefs.getInt("pauseSeconds", 10)
        set(value) = prefs.edit().putInt("pauseSeconds", value.coerceIn(3, 120)).apply()

    /** After "Continue", the app is not interrupted again for this long. */
    var graceSeconds: Int
        get() = prefs.getInt("graceSeconds", 60)
        set(value) = prefs.edit().putInt("graceSeconds", value.coerceIn(0, 3600)).apply()

    var protectionEnabled: Boolean
        get() = prefs.getBoolean("protectionEnabled", false)
        set(value) = prefs.edit().putBoolean("protectionEnabled", value).apply()

    /** Colours for the native pause screen, derived from the user's settings. */
    fun pauseColors(): PauseColors {
        val accent = accentColor
        val bg = when (pauseBackground) {
            "black" -> android.graphics.Color.BLACK
            "tinted" -> android.graphics.Color.rgb(
                (android.graphics.Color.red(accent) * 0.16).toInt() + 6,
                (android.graphics.Color.green(accent) * 0.16).toInt() + 6,
                (android.graphics.Color.blue(accent) * 0.16).toInt() + 6)
            else -> android.graphics.Color.parseColor("#0F1B2D")
        }
        // Go back is the calm, encouraged choice: a light tint of the accent.
        val back = android.graphics.Color.rgb(
            (android.graphics.Color.red(accent) + (255 - android.graphics.Color.red(accent)) * 0.55).toInt(),
            (android.graphics.Color.green(accent) + (255 - android.graphics.Color.green(accent)) * 0.55).toInt(),
            (android.graphics.Color.blue(accent) + (255 - android.graphics.Color.blue(accent)) * 0.55).toInt())
        return PauseColors(bg, accent, back)
    }

    companion object {
        const val DEFAULT_ALTERNATIVE = "Stretch, drink some water, or message someone you care about."
        val DEFAULT_ACCENT = android.graphics.Color.parseColor("#3E7CB1")
        val BACKGROUNDS = setOf("navy", "tinted", "black")
    }
}

class PauseColors(val bg: Int, val accent: Int, val back: Int)

enum class PauseEventType { SHOWN, CONTINUED, WENT_BACK, DISMISSED }

object PauseStyles {
    /** Must match the modules registered in [PauseModules]. */
    val all = setOf("breathing", "quiet", "intent", "box", "timecheck", "hold", "quote", "alternative")
}

/**
 * Apps that tell Android to hide all third-party overlay windows, so a pause screen can never
 * be shown over them (verified for system Settings: WindowManager mForceHideNonSystemOverlayWindow).
 */
object NotPausable { val packages = setOf("com.android.settings") }

/** Append-only local event log (one JSON object per line). Never leaves the device. */
class EventStore(context: Context) {
    private val file = File(context.applicationContext.filesDir, "events.jsonl")

    @Synchronized
    fun record(pkg: String, type: PauseEventType, reason: String? = null) {
        val obj = JSONObject()
            .put("ts", System.currentTimeMillis())
            .put("pkg", pkg)
            .put("type", type.name)
        if (reason != null) obj.put("reason", reason)
        val line = obj.toString()
        file.appendText(line + "\n")
    }

    /** Counts since local midnight. */
    @Synchronized
    fun todayStats(): Map<String, Int> {
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }
        val start = cal.timeInMillis
        val counts = mutableMapOf("shown" to 0, "continued" to 0, "wentBack" to 0)
        if (!file.exists()) return counts
        file.forEachLine { raw ->
            try {
                val o = JSONObject(raw)
                if (o.getLong("ts") >= start) {
                    when (o.getString("type")) {
                        PauseEventType.SHOWN.name -> counts["shown"] = counts.getValue("shown") + 1
                        PauseEventType.CONTINUED.name -> counts["continued"] = counts.getValue("continued") + 1
                        PauseEventType.WENT_BACK.name -> counts["wentBack"] = counts.getValue("wentBack") + 1
                    }
                }
            } catch (_: Exception) { /* skip corrupt line */ }
        }
        return counts
    }

    /** How many times [type] was logged for [pkg] since local midnight. */
    @Synchronized
    fun countToday(pkg: String, type: PauseEventType): Int {
        if (!file.exists()) return 0
        val start = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        var n = 0
        file.forEachLine { raw ->
            try {
                val o = JSONObject(raw)
                if (o.getLong("ts") >= start && o.getString("pkg") == pkg &&
                    o.getString("type") == type.name) n++
            } catch (_: Exception) { /* skip corrupt line */ }
        }
        return n
    }

    @Synchronized
    fun clear() { file.delete() }
}
