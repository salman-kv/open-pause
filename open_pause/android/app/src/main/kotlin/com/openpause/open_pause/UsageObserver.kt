package com.openpause.open_pause

import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context

/**
 * Detects which app came to the foreground by polling UsageStatsManager.queryEvents.
 *
 * Android has no push callback for "app X was opened", so detection delay is bounded below
 * by the poll interval. [onForeground] is invoked with the package of the most recent
 * ACTIVITY_RESUMED event in each batch, the event timestamp, and when we noticed it.
 */
class UsageObserver(
    context: Context,
    /** Returns false for transient system UI (permission dialogs, share sheets...) which must not count as "the user left". */
    private val isRealApp: (String) -> Boolean,
    private val onForeground: (pkg: String, eventTs: Long, detectedAt: Long) -> Unit,
) {
    private val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
    private val seen = HashSet<String>()

    /** Package of the last RESUMED event we have processed. Used to ignore intra-app transitions. */
    var lastForeground: String? = null
        private set

    fun poll() {
        val now = System.currentTimeMillis()
        // Small overlapping window; duplicates are filtered with [seen].
        val events = usm.queryEvents(now - WINDOW_MS, now + 500) ?: return
        val e = UsageEvents.Event()
        var latestPkg: String? = null
        var latestTs = 0L
        while (events.hasNextEvent()) {
            events.getNextEvent(e)
            if (e.eventType != UsageEvents.Event.ACTIVITY_RESUMED) continue
            val key = "${e.packageName}|${e.timeStamp}"
            if (!seen.add(key)) continue
            if (!isRealApp(e.packageName)) continue
            latestPkg = e.packageName
            latestTs = e.timeStamp
        }
        // prune
        if (seen.size > 200) seen.clear()

        val pkg = latestPkg ?: return
        // Same app moving between its own activities is not a new "open".
        if (pkg == lastForeground) return
        lastForeground = pkg
        onForeground(pkg, latestTs, now)
    }

    fun reset() { lastForeground = null; seen.clear() }

    companion object {
        private const val WINDOW_MS = 2500L
    }
}
