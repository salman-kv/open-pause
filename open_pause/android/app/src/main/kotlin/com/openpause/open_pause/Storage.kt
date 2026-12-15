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

    companion object {
        const val DEFAULT_ALTERNATIVE = "Stretch, drink some water, or message someone you care about."
    }
}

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
