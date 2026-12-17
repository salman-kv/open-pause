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

    /** The user's own quotes for the "quote" style (newest first), at most [MAX_QUOTES]. */
    var customQuotes: List<String>
        get() = readList("customQuotes")
        set(value) = writeList("customQuotes",
            value.map { it.trim().take(MAX_QUOTE_LEN) }.filter { it.isNotEmpty() }.distinct().take(MAX_QUOTES))

    /** "mix": own quotes plus the built-in ones. "mine": only the user's own (if there are any). */
    var quoteMode: String
        get() = prefs.getString("quoteMode", "mix")?.takeIf { it == "mix" || it == "mine" } ?: "mix"
        set(value) = prefs.edit().putString("quoteMode", if (value == "mine") "mine" else "mix").apply()

    /**
     * People the "call" style offers, as (name, phone number), at most [MAX_CONTACTS]. They are
     * picked with the system contact picker, so the app never gets permission to read all contacts.
     */
    var favContacts: List<Pair<String, String>>
        get() = try {
            val arr = org.json.JSONArray(prefs.getString("favContacts", "[]") ?: "[]")
            (0 until arr.length()).mapNotNull {
                val o = arr.optJSONObject(it) ?: return@mapNotNull null
                val n = o.optString("name").trim()
                val p = o.optString("number").trim()
                if (n.isEmpty() || p.isEmpty()) null else n to p
            }
        } catch (_: Throwable) { emptyList() }
        set(value) {
            val arr = org.json.JSONArray()
            value.distinctBy { it.second.filter(Char::isDigit) }.take(MAX_CONTACTS).forEach {
                arr.put(JSONObject().put("name", it.first.trim().take(60)).put("number", it.second.trim().take(32)))
            }
            prefs.edit().putString("favContacts", arr.toString()).apply()
        }

    /**
     * Things the user would rather do ("Drawing", "Riding"...), each with an optional photo kept in
     * the app's files folder, at most [MAX_HOBBIES]. Older versions stored plain names; both load.
     */
    var hobbies: List<Hobby>
        get() = try {
            val arr = org.json.JSONArray(prefs.getString("hobbies", "[]") ?: "[]")
            (0 until arr.length()).mapNotNull { i ->
                when (val o = arr.opt(i)) {
                    is JSONObject -> Hobby(o.optString("name"), o.optString("image"))
                    is String -> Hobby(o, "")
                    else -> null
                }
            }.filter { it.name.isNotBlank() }
        } catch (_: Throwable) { emptyList() }
        set(value) {
            val arr = org.json.JSONArray()
            value.map { Hobby(it.name.trim().take(MAX_HOBBY_LEN), it.image) }
                .filter { it.name.isNotEmpty() }
                .distinctBy { it.name.lowercase() }.take(MAX_HOBBIES)
                .forEach { arr.put(JSONObject().put("name", it.name).put("image", it.image)) }
            prefs.edit().putString("hobbies", arr.toString()).apply()
        }

    private fun readList(key: String): List<String> = try {
        val arr = org.json.JSONArray(prefs.getString(key, "[]") ?: "[]")
        (0 until arr.length()).map { arr.optString(it) }.filter { it.isNotBlank() }
    } catch (_: Throwable) { emptyList() }

    private fun writeList(key: String, v: List<String>) {
        val arr = org.json.JSONArray(); v.forEach { arr.put(it) }
        prefs.edit().putString(key, arr.toString()).apply()
    }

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
            // Never chosen yet: start with every style mixed (call/hobby skip themselves until set up).
            if (raw == null) return PauseStyles.all.toList()
            val list = raw.split(',').filter { it in PauseStyles.all }.distinct()
            return if (list.isEmpty()) listOf(pauseStyle) else list
        }
        set(value) {
            val clean = value.filter { it in PauseStyles.all }.distinct().ifEmpty { listOf("breathing") }
            prefs.edit().putString("pauseStyles", clean.joinToString(",")).putString("pauseStyle", clean.first()).apply()
        }

    private var lastPicked: String? = null

    /** The style for the next pause: random among [pauseStyles], avoiding an immediate repeat. */
    fun pickStyle(): String {
        // "call" and "hobby" need the user to have set something up; skip them until then.
        val usable = pauseStyles.filter {
            (it != "call" || favContacts.isNotEmpty()) && (it != "hobby" || hobbies.isNotEmpty())
        }
        val all = usable.ifEmpty { listOf("breathing") }
        if (all.size == 1) return all.first()
        val choices = all.filter { it != lastPicked }.ifEmpty { all }
        return choices.random().also { lastPicked = it }
    }

    /** Accent colour (ARGB int) used by the app and the pause screen. */
    var accentColor: Int
        get() = prefs.getInt("accentColor", DEFAULT_ACCENT)
        set(value) = prefs.edit().putInt("accentColor", value or (0xFF shl 24)).apply()

    /**
     * Pause screen background: one of [BACKGROUNDS]. "image" uses [backgroundImage]; "tinted" is a
     * dark shade of the accent; the others are fixed dark gradients ("black" is the default).
     */
    var pauseBackground: String
        get() = prefs.getString("pauseBackground", "black")?.takeIf { it in BACKGROUNDS } ?: "black"
        set(value) = prefs.edit().putString("pauseBackground", if (value in BACKGROUNDS) value else "black").apply()

    /** Absolute path of the user's own background picture ("" = none). A copy kept in app storage. */
    var backgroundImage: String
        get() = prefs.getString("backgroundImage", "") ?: ""
        set(value) = prefs.edit().putString("backgroundImage", value).apply()

    /** How much the picture is darkened so text stays readable, 0..90 (percent). */
    var imageDim: Int
        get() = prefs.getInt("imageDim", 55)
        set(value) = prefs.edit().putInt("imageDim", value.coerceIn(0, 90)).apply()

    /**
     * How the picture fills the screen: "fill" (cover, cropped), "fit" (whole picture, bars if the
     * shape differs), "stretch" (fills exactly, may distort) or "custom" (fill, then [imageZoom] and pan).
     */
    var imageFit: String
        get() = prefs.getString("imageFit", "fill")?.takeIf { it in FITS } ?: "fill"
        set(value) = prefs.edit().putString("imageFit", if (value in FITS) value else "fill").apply()

    /** Extra zoom for the "custom" fit, 100..300 (percent). */
    var imageZoom: Int
        get() = prefs.getInt("imageZoom", 100)
        set(value) = prefs.edit().putInt("imageZoom", value.coerceIn(100, 300)).apply()

    /** Pan for the "custom" fit, -100..100: -100 shows the left edge, 100 the right edge. */
    var imageX: Int
        get() = prefs.getInt("imageX", 0)
        set(value) = prefs.edit().putInt("imageX", value.coerceIn(-100, 100)).apply()

    /** Pan for the "custom" fit, -100..100: -100 shows the top edge, 100 the bottom edge. */
    var imageY: Int
        get() = prefs.getInt("imageY", 0)
        set(value) = prefs.edit().putInt("imageY", value.coerceIn(-100, 100)).apply()

    /** Soften the picture (cheap: it is decoded small and scaled up). */
    var imageBlur: Boolean
        get() = prefs.getBoolean("imageBlur", true)
        set(value) = prefs.edit().putBoolean("imageBlur", value).apply()

    /** "card" (a centred dark card with the stats, like a dialog) or "full" (the whole screen). */
    var pauseLayout: String
        get() = prefs.getString("pauseLayout", "full")?.takeIf { it == "card" || it == "full" } ?: "full"
        set(value) = prefs.edit().putString("pauseLayout", if (value == "full") "full" else "card").apply()

    /** Show "Today's usage" and "Opens today" on the pause screen. */
    var showStats: Boolean
        get() = prefs.getBoolean("showStats", true)
        set(value) = prefs.edit().putBoolean("showStats", value).apply()

    /** App theme: "system", "light" or "dark" (only the Flutter app uses this). */
    var themeMode: String
        get() = prefs.getString("themeMode", "dark")?.takeIf { it in setOf("system", "light", "dark") } ?: "dark"
        set(value) = prefs.edit().putString("themeMode", if (value in setOf("system", "light", "dark")) value else "dark").apply()

    /** Breathing pace: "balanced" (4 s in, 4 s out), "calm" (4 s in, 6 s out) or "deep" (5 s in, 5 s out). */
    var breathPace: String
        get() = prefs.getString("breathPace", "balanced")?.takeIf { it in PACES } ?: "balanced"
        set(value) = prefs.edit().putString("breathPace", if (value in PACES) value else "balanced").apply()

    /** Soft vibration when a breathing phase changes and when a hold or challenge is completed. */
    var haptics: Boolean
        get() = prefs.getBoolean("haptics", true)
        set(value) = prefs.edit().putBoolean("haptics", value).apply()

    /** Calm static visuals instead of continuous motion (also on when the system animations are off). */
    var reduceMotion: Boolean
        get() = prefs.getBoolean("reduceMotion", false)
        set(value) = prefs.edit().putBoolean("reduceMotion", value).apply()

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
        fun c(hex: String) = android.graphics.Color.parseColor(hex)
        fun tint(f: Double, add: Int) = android.graphics.Color.rgb(
            (android.graphics.Color.red(accent) * f).toInt() + add,
            (android.graphics.Color.green(accent) * f).toInt() + add,
            (android.graphics.Color.blue(accent) * f).toInt() + add)
        // top -> bottom of the background gradient
        val (top, bottom) = when (pauseBackground) {
            "charcoal" -> c("#17171B") to c("#050506")
            "midnight" -> c("#14213D") to c("#070B16")
            "dusk" -> c("#2A1B3D") to c("#0B0713")
            "forest" -> c("#14301F") to c("#050C08")
            "tinted" -> tint(0.22, 8) to tint(0.08, 4)
            "navy" -> c("#0F1B2D") to c("#0F1B2D")
            else -> c("#000000") to c("#000000") // "black" and "image" (the picture sits on top)
        }
        // Go back is the calm, encouraged choice: a near-white pill tinted by the accent.
        return PauseColors(bg = bottom, bgTop = top, accent = accent, back = lightenColor(accent, 0.86f))
    }

    private fun lightenColor(c: Int, f: Float) = android.graphics.Color.rgb(
        (android.graphics.Color.red(c) + (255 - android.graphics.Color.red(c)) * f).toInt(),
        (android.graphics.Color.green(c) + (255 - android.graphics.Color.green(c)) * f).toInt(),
        (android.graphics.Color.blue(c) + (255 - android.graphics.Color.blue(c)) * f).toInt())

    companion object {
        const val DEFAULT_ALTERNATIVE = "Stretch, drink some water, or message someone you care about."
        /** Soft lilac: reads as white-ish on black, like the reference "mindful" look. */
        val DEFAULT_ACCENT = android.graphics.Color.parseColor("#CFCBF2")
        val BACKGROUNDS = setOf("black", "charcoal", "midnight", "dusk", "forest", "tinted", "navy", "image")
        val PACES = setOf("balanced", "calm", "deep")
        val FITS = setOf("fill", "fit", "stretch", "custom")
    }
}

class PauseColors(val bg: Int, val bgTop: Int, val accent: Int, val back: Int)

enum class PauseEventType { SHOWN, CONTINUED, WENT_BACK, DISMISSED }

const val MAX_QUOTES = 60
const val MAX_QUOTE_LEN = 200
const val MAX_CONTACTS = 6
const val MAX_HOBBIES = 12
const val MAX_HOBBY_LEN = 40

object PauseStyles {
    /** Must match the modules registered in [PauseModules]. */
    val all = setOf(
        "breathing", "quiet", "intent", "box", "timecheck", "hold", "quote", "alternative",
        "lookaway", "challenge", "call", "hobby",
    )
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

/** One thing the user would rather do; [image] is the absolute path of their photo, or empty. */
data class Hobby(val name: String, val image: String = "")
