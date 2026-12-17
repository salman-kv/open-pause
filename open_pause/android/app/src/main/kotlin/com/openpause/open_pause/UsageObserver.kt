package com.openpause.open_pause

import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context

/**
 * Detects which app came to the foreground by polling UsageStatsManager.queryEvents.
 *
 * Android has no push callback for "app X was opened", so detection is a poll. The poll is kept
 * as cheap as possible because it runs for as long as the screen is on:
 *  - it only asks for events newer than the last one it handled (plus a tiny overlap), not a
 *    fixed multi-second window every time;
 *  - one [UsageEvents.Event] object is reused and nothing is allocated per event;
 *  - duplicates are filtered with a small fixed ring, not a growing set of strings.
 *
 * [onForeground] is invoked with the package of the most recent ACTIVITY_RESUMED event in each
 * batch, the event timestamp, and when we noticed it.
 */
class UsageObserver(
    context: Context,
    /** Returns false for transient system UI (permission dialogs, share sheets...) which must not count as "the user left". */
    private val isRealApp: (String) -> Boolean,
    /** True for the home launcher, which also hosts the Recents screen. */
    private val isHome: (String) -> Boolean = { false },
    private val onForeground: (pkg: String, eventTs: Long, detectedAt: Long) -> Unit,
) {
    private val usm = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
    private val event = UsageEvents.Event()

    // The last few RESUMED events already handled (package + time), to ignore the overlap.
    private val ringPkg = arrayOfNulls<String>(RING)
    private val ringTs = LongArray(RING)
    private var ringPos = 0

    /** Newest event time (of any type) handled so far; the next query starts just before it. */
    private var newestTs = 0L

    // Coming back from Recents: on stock Android (Pixel) the app stays "resumed" underneath while
    // Recents is open, so returning to it produces no event for the app at all. The only trace is
    // the launcher being paused again. [beforeHome] is the app that was in front when the launcher
    // came up; if the launcher then pauses and no other app is resumed, that app is back.
    private var beforeHome: String? = null
    private var beforeHomeAt = 0L
    private var homeResumedTs = 0L
    private var homePausedTs = 0L

    /** Package of the last RESUMED event we have processed. Used to ignore intra-app transitions. */
    @Volatile
    var lastForeground: String? = null
        private set

    /** When [lastForeground] last changed (wall clock), so callers can slow down when nothing happens. */
    var lastChangeAt = 0L
        private set

    fun poll() {
        val now = System.currentTimeMillis()
        val from = if (newestTs == 0L) now - FIRST_WINDOW_MS
        else maxOf(newestTs - OVERLAP_MS, now - MAX_WINDOW_MS)
        val events = usm.queryEvents(from, now + 500) ?: return
        var latestPkg: String? = null
        var latestTs = 0L
        var newest = newestTs
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val ts = event.timeStamp
            if (ts > newest) newest = ts
            if (event.eventType == UsageEvents.Event.ACTIVITY_PAUSED) {
                val p = event.packageName
                if (p != null && ts > homePausedTs && isHome(p)) homePausedTs = ts
                continue
            }
            if (event.eventType != UsageEvents.Event.ACTIVITY_RESUMED) continue
            val pkg = event.packageName ?: continue
            if (handled(pkg, ts)) continue
            remember(pkg, ts)
            if (!isRealApp(pkg)) continue
            latestPkg = pkg
            latestTs = ts
        }
        newestTs = newest

        val pkg = latestPkg
        if (pkg == null) { maybeReturnFromHome(now); return }
        // Same app moving between its own activities is not a new "open".
        if (pkg == lastForeground) return
        val prev = lastForeground
        lastForeground = pkg
        lastChangeAt = now
        if (isHome(pkg)) {
            if (prev != null && !isHome(prev)) { beforeHome = prev; beforeHomeAt = now }
            homeResumedTs = latestTs
        } else {
            beforeHome = null
        }
        onForeground(pkg, latestTs, now)
    }

    /** The launcher paused again and nothing else came up: the app behind it is back in front. */
    private fun maybeReturnFromHome(now: Long) {
        val back = beforeHome ?: return
        val fg = lastForeground ?: return
        if (!isHome(fg)) return
        if (homePausedTs <= homeResumedTs) return
        // Give a real launch (launcher paused, then the new app resumed) time to show up first.
        if (now - homePausedTs < RETURN_DEBOUNCE_MS) return
        beforeHome = null
        if (now - beforeHomeAt > RETURN_MAX_MS) return
        lastForeground = back
        lastChangeAt = now
        onForeground(back, homePausedTs, now)
    }

    private fun handled(pkg: String, ts: Long): Boolean {
        for (i in 0 until RING) if (ringTs[i] == ts && pkg == ringPkg[i]) return true
        return false
    }

    private fun remember(pkg: String, ts: Long) {
        ringPkg[ringPos] = pkg
        ringTs[ringPos] = ts
        ringPos = (ringPos + 1) % RING
    }

    /**
     * Forget which app was in front, without losing our place in the event stream. Used when the
     * user walks away from a pause (Home or Recents): coming back to the same app must count as a
     * new open, not as "the same app still in front".
     */
    fun forgetForeground() {
        lastForeground = null
    }

    fun reset() {
        lastForeground = null
        lastChangeAt = System.currentTimeMillis()
        newestTs = 0L
        beforeHome = null
        homeResumedTs = 0L
        homePausedTs = 0L
        ringPos = 0
        java.util.Arrays.fill(ringPkg, null)
        java.util.Arrays.fill(ringTs, 0L)
    }

    companion object {
        /** On the very first poll: only an app resumed in the last couple of seconds counts. */
        private const val FIRST_WINDOW_MS = 2500L
        /** The next query starts this far before the newest event, to catch a late-reported one. */
        private const val OVERLAP_MS = 400L
        /** Never look further back than this (e.g. after a long screen-off). */
        private const val MAX_WINDOW_MS = 10 * 60_000L
        private const val RING = 16
        /** After the launcher pauses, wait this long for another app to resume before deciding. */
        private const val RETURN_DEBOUNCE_MS = 300L
        /** Only treat a launcher pause as "back to the app" if the launcher came up this recently. */
        private const val RETURN_MAX_MS = 90_000L
    }
}
