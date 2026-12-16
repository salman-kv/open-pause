// SharedStore.swift
//
// Compiled into EVERY target: Runner, ShieldConfigurationExtension, ShieldActionExtension and
// DeviceActivityMonitorExtension (tick all four in File Inspector > Target Membership).
//
// Everything the targets need to share lives in the App Group container: config, the event log,
// the Screen Time selection, "launch passes" and re-shield bookkeeping. It mirrors Android's
// ConfigStore/EventStore (Storage.kt) so the event log has the same shape on both platforms.
//
// NOT compiled or run yet: written on Windows without Xcode. See ios/IOS_SETUP.md.

import Foundation
#if canImport(FamilyControls)
import FamilyControls
import ManagedSettings
#endif

enum OpenPauseGroup {
    /// Must match the App Group capability on all four targets.
    static let id = "group.com.openpause.openPause"
}

enum PauseStyles {
    /// Must match PauseStyles in Storage.kt and pauseStyles in home_screen.dart.
    static let all: Set<String> = [
        "breathing", "quiet", "intent", "box", "timecheck", "hold", "quote", "alternative",
        "lookaway", "challenge",
    ]
}

final class SharedStore {
    static let shared = SharedStore()

    static let defaultAlternative =
        "Stretch, drink some water, or message someone you care about."

    private let defaults: UserDefaults
    private let eventsURL: URL
    private let lock = NSLock()

    private init() {
        defaults = UserDefaults(suiteName: OpenPauseGroup.id) ?? .standard
        let dir = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: OpenPauseGroup.id)
            ?? FileManager.default.temporaryDirectory
        eventsURL = dir.appendingPathComponent("events.jsonl")
    }

    // MARK: Config (same keys and limits as Android)

    var pauseStyle: String {
        get {
            let v = defaults.string(forKey: "pauseStyle") ?? "breathing"
            return PauseStyles.all.contains(v) ? v : "breathing"
        }
        set { defaults.set(PauseStyles.all.contains(newValue) ? newValue : "breathing", forKey: "pauseStyle") }
    }

    /// Styles to rotate through (one = fixed, several = random, never the same twice in a row).
    var pauseStyles: [String] {
        get {
            let list = (defaults.stringArray(forKey: "pauseStyles") ?? []).filter { PauseStyles.all.contains($0) }
            return list.isEmpty ? [pauseStyle] : list
        }
        set {
            var seen = Set<String>()
            let clean = newValue.filter { PauseStyles.all.contains($0) && seen.insert($0).inserted }
            let chosen = clean.isEmpty ? ["breathing"] : clean
            defaults.set(chosen, forKey: "pauseStyles")
            pauseStyle = chosen[0]
        }
    }

    /// The style for the next pause.
    func pickStyle() -> String {
        let all = pauseStyles
        if all.count == 1 { return all[0] }
        let last = defaults.string(forKey: "lastPicked")
        let choices = all.filter { $0 != last }
        let pick = (choices.isEmpty ? all : choices).randomElement() ?? all[0]
        defaults.set(pick, forKey: "lastPicked")
        return pick
    }

    /// Accent colour as an ARGB int (shared with the Flutter app's theme and pause screens).
    var accentColor: Int {
        get { (defaults.object(forKey: "accentColor") as? Int) ?? 0xFFCFCBF2 }
        set { defaults.set(newValue | (0xFF << 24), forKey: "accentColor") }
    }

    static let backgrounds = ["black", "charcoal", "midnight", "dusk", "forest", "tinted", "navy", "image"]

    /// "image" only counts while a picture file exists; otherwise it reads as plain black.
    var pauseBackground: String {
        get {
            let v = defaults.string(forKey: "pauseBackground") ?? "black"
            let ok = SharedStore.backgrounds.contains(v) ? v : "black"
            return ok == "image" && backgroundImage.isEmpty ? "black" : ok
        }
        set { defaults.set(SharedStore.backgrounds.contains(newValue) ? newValue : "black", forKey: "pauseBackground") }
    }

    var themeMode: String {
        get { defaults.string(forKey: "themeMode") ?? "dark" }
        set { defaults.set(["system", "light", "dark"].contains(newValue) ? newValue : "dark", forKey: "themeMode") }
    }

    /// "card" (centred dark card) or "full" (whole screen).
    var pauseLayout: String {
        get { defaults.string(forKey: "pauseLayout") == "full" ? "full" : "card" }
        set { defaults.set(newValue == "full" ? "full" : "card", forKey: "pauseLayout") }
    }

    /// Path of the user's background photo inside the App Group container ("" = none).
    var backgroundImage: String {
        get {
            let p = defaults.string(forKey: "backgroundImage") ?? ""
            return !p.isEmpty && FileManager.default.fileExists(atPath: p) ? p : ""
        }
        set { defaults.set(newValue, forKey: "backgroundImage") }
    }

    /// How dark the scrim over the photo is, 0...90 percent.
    var imageDim: Int {
        get { min(max((defaults.object(forKey: "imageDim") as? Int) ?? 55, 0), 90) }
        set { defaults.set(min(max(newValue, 0), 90), forKey: "imageDim") }
    }

    var imageBlur: Bool {
        get { defaults.object(forKey: "imageBlur") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "imageBlur") }
    }

    /// "fill", "fit", "stretch" or "custom" (fill, then zoom and pan).
    var imageFit: String {
        get {
            let v = defaults.string(forKey: "imageFit") ?? "fill"
            return ["fill", "fit", "stretch", "custom"].contains(v) ? v : "fill"
        }
        set { defaults.set(newValue, forKey: "imageFit") }
    }

    /// 100...300 percent, used by "custom".
    var imageZoom: Int {
        get { min(max((defaults.object(forKey: "imageZoom") as? Int) ?? 100, 100), 300) }
        set { defaults.set(min(max(newValue, 100), 300), forKey: "imageZoom") }
    }

    /// -100...100: -100 shows the left edge, 100 the right edge.
    var imageX: Int {
        get { min(max((defaults.object(forKey: "imageX") as? Int) ?? 0, -100), 100) }
        set { defaults.set(min(max(newValue, -100), 100), forKey: "imageX") }
    }

    /// -100...100: -100 shows the top edge, 100 the bottom edge.
    var imageY: Int {
        get { min(max((defaults.object(forKey: "imageY") as? Int) ?? 0, -100), 100) }
        set { defaults.set(min(max(newValue, -100), 100), forKey: "imageY") }
    }

    var showStats: Bool {
        get { defaults.object(forKey: "showStats") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "showStats") }
    }

    /// Where the background photo lives (shared container, so it survives app updates).
    var containerDirectory: URL {
        eventsURL.deletingLastPathComponent()
    }

    /// Copies a picked photo in, replaces any earlier one, and switches the background to it.
    @discardableResult
    func importBackground(from source: URL) -> Bool {
        let fm = FileManager.default
        let dest = containerDirectory.appendingPathComponent("pause_bg_\(Int(Date().timeIntervalSince1970)).jpg")
        do {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: source, to: dest)
        } catch { return false }
        removeBackgroundFile()
        backgroundImage = dest.path
        pauseBackground = "image"
        return true
    }

    /// Deletes the photo and falls back to plain black if it was in use.
    func clearBackground() {
        let wasImage = defaults.string(forKey: "pauseBackground") == "image"
        removeBackgroundFile()
        backgroundImage = ""
        if wasImage { pauseBackground = "black" }
    }

    private func removeBackgroundFile() {
        let p = defaults.string(forKey: "backgroundImage") ?? ""
        if !p.isEmpty { try? FileManager.default.removeItem(atPath: p) }
    }

    /// "balanced" (4 s in, 4 s out), "calm" (4 in, 6 out) or "deep" (5 in, 5 out).
    var breathPace: String {
        get { defaults.string(forKey: "breathPace") ?? "balanced" }
        set { defaults.set(["balanced", "calm", "deep"].contains(newValue) ? newValue : "balanced", forKey: "breathPace") }
    }

    var haptics: Bool {
        get { defaults.object(forKey: "haptics") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "haptics") }
    }

    var reduceMotion: Bool {
        get { defaults.bool(forKey: "reduceMotion") }
        set { defaults.set(newValue, forKey: "reduceMotion") }
    }

    var pauseSeconds: Int {
        get { (defaults.object(forKey: "pauseSeconds") as? Int) ?? 10 }
        set { defaults.set(min(max(newValue, 3), 120), forKey: "pauseSeconds") }
    }

    /// After "Continue", the app is not interrupted again for this long.
    var graceSeconds: Int {
        get { (defaults.object(forKey: "graceSeconds") as? Int) ?? 60 }
        set { defaults.set(min(max(newValue, 0), 3600), forKey: "graceSeconds") }
    }

    var alternativeText: String {
        get {
            let v = defaults.string(forKey: "alternativeText") ?? ""
            return v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? SharedStore.defaultAlternative : v
        }
        set { defaults.set(String(newValue.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140)), forKey: "alternativeText") }
    }

    var protectionEnabled: Bool {
        get { defaults.bool(forKey: "protectionEnabled") }
        set { defaults.set(newValue, forKey: "protectionEnabled") }
    }

    /// Apps chosen for the Shortcuts route (keys of KnownApp, e.g. "instagram").
    var monitored: Set<String> {
        get { Set(defaults.stringArray(forKey: "monitored") ?? []) }
        set { defaults.set(Array(newValue), forKey: "monitored") }
    }

    // MARK: Events (append-only JSON lines, never leaves the device)

    func record(_ key: String, _ type: String, reason: String? = nil) {
        lock.lock(); defer { lock.unlock() }
        var obj: [String: Any] = [
            "ts": Int(Date().timeIntervalSince1970 * 1000), "pkg": key, "type": type,
        ]
        if let reason { obj["reason"] = reason }
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              var line = String(data: data, encoding: .utf8) else { return }
        line += "\n"
        if let h = try? FileHandle(forWritingTo: eventsURL) {
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: Data(line.utf8))
        } else {
            try? line.write(to: eventsURL, atomically: true, encoding: .utf8)
        }
    }

    private func eventsToday() -> [[String: Any]] {
        lock.lock(); defer { lock.unlock() }
        guard let text = try? String(contentsOf: eventsURL, encoding: .utf8) else { return [] }
        let start = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970 * 1000
        return text.split(separator: "\n").compactMap { line in
            guard let d = line.data(using: .utf8),
                  let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let ts = o["ts"] as? Double ?? (o["ts"] as? Int).map(Double.init),
                  ts >= start else { return nil }
            return o
        }
    }

    func todayStats() -> [String: Int] {
        var c = ["shown": 0, "continued": 0, "wentBack": 0]
        for o in eventsToday() {
            switch o["type"] as? String {
            case "SHOWN": c["shown", default: 0] += 1
            case "CONTINUED": c["continued", default: 0] += 1
            case "WENT_BACK": c["wentBack", default: 0] += 1
            default: break
            }
        }
        return c
    }

    func countToday(_ key: String, _ type: String) -> Int {
        eventsToday().filter { ($0["pkg"] as? String) == key && ($0["type"] as? String) == type }.count
    }

    func clearEvents() {
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: eventsURL)
    }

    // MARK: Launch pass (Shortcuts route)
    //
    // After the user continues, the app gets a short pass. The automation fires again when we
    // open the target app; seeing a valid pass, the App Intent returns silently instead of
    // bouncing the user back into Open Pause (the "infinite loop").

    func grantLaunchPass(_ key: String, seconds: Int) {
        var passes = (defaults.dictionary(forKey: "passes") as? [String: Double]) ?? [:]
        // At least 10 s so the immediate re-trigger from opening the target app is covered.
        passes[key] = Date().timeIntervalSince1970 + Double(max(seconds, 10))
        defaults.set(passes, forKey: "passes")
    }

    func hasValidPass(_ key: String) -> Bool {
        let passes = (defaults.dictionary(forKey: "passes") as? [String: Double]) ?? [:]
        guard let until = passes[key] else { return false }
        return until > Date().timeIntervalSince1970
    }

    // MARK: Pending pause (App Intent -> Flutter)

    func setPending(_ dict: [String: Any]) {
        defaults.set(dict, forKey: "pending")
    }

    /// Returns and clears the queued pause, if any and not stale (older than 2 minutes).
    func takePending() -> [String: Any]? {
        guard let d = defaults.dictionary(forKey: "pending") else { return nil }
        defaults.removeObject(forKey: "pending")
        if let ts = d["queuedAt"] as? Double, Date().timeIntervalSince1970 - ts > 120 { return nil }
        return d
    }

    // MARK: Screen Time (shield route)

    #if canImport(FamilyControls)
    func selection() -> FamilyActivitySelection? {
        guard let data = defaults.data(forKey: "selection") else { return nil }
        return try? JSONDecoder().decode(FamilyActivitySelection.self, from: data)
    }

    func saveSelection(_ s: FamilyActivitySelection) {
        defaults.set(try? JSONEncoder().encode(s), forKey: "selection")
    }

    /// Number of picked apps + categories + sites.
    func selectionCount() -> Int {
        guard let s = selection() else { return 0 }
        return s.applicationTokens.count + s.categoryTokens.count + s.webDomainTokens.count
    }

    /// A stable string for an app token, used as the key in events and per-app settings.
    static func key(for token: ApplicationToken) -> String {
        (try? JSONEncoder().encode(token).base64EncodedString()) ?? "unknown"
    }

    /// Until when the shield is lifted for a token ("Continue" on the shield), so the monitor
    /// extension can tell an early interval end from a real one.
    func setUnlockUntil(_ key: String, _ date: Date) {
        var m = (defaults.dictionary(forKey: "unlockUntil") as? [String: Double]) ?? [:]
        m[key] = date.timeIntervalSince1970
        defaults.set(m, forKey: "unlockUntil")
    }

    func clearExpiredUnlocks() {
        let now = Date().timeIntervalSince1970
        let m = ((defaults.dictionary(forKey: "unlockUntil") as? [String: Double]) ?? [:]).filter { $0.value > now }
        defaults.set(m, forKey: "unlockUntil")
    }

    func hasActiveUnlock() -> Bool {
        let now = Date().timeIntervalSince1970
        return ((defaults.dictionary(forKey: "unlockUntil") as? [String: Double]) ?? [:]).values.contains { $0 > now }
    }
    #endif
}

// MARK: Shield wording (text-only versions of the pause styles)

/// What the system shield can show for each style. Apple's shield has a title, a subtitle and
/// two buttons only: no animation, countdown or input, so those styles degrade to text.
enum ShieldCopy {
    static let quotes = [
        "You can do anything, but not everything.",
        "What you pay attention to grows.",
        "Don't confuse being busy with being productive.",
        "Do less, but better.",
        "Your attention is the most valuable thing you own.",
        "Be where your feet are.",
        "Is this how you want to spend the next ten minutes?",
        "Nothing here is urgent. Breathe first.",
    ]

    static func make(style: String, appName: String, alternative: String, opensToday: Int)
        -> (title: String, subtitle: String)
    {
        switch style {
        case "box":
            return ("Box breathing",
                    "Breathe in for 4, hold for 4, out for 4, hold for 4. Then decide about \(appName).")
        case "intent":
            return ("What did you come here to do?",
                    "Decide first, then continue to \(appName).")
        case "timecheck":
            let n = max(opensToday, 1)
            return ("Time check",
                    n == 1 ? "This is the first time you've opened \(appName) today."
                           : "You've opened \(appName) \(n) times today.")
        case "quote":
            return ("A thought", "\u{201C}\(quotes.randomElement() ?? quotes[0])\u{201D}")
        case "alternative":
            return ("Maybe instead", alternative)
        case "lookaway":
            return ("Look away",
                    "Look at something far away for 20 seconds, then decide about \(appName).")
        case "challenge":
            return ("Tiny challenge", "Open Open Pause to solve a quick sum before \(appName).")
        case "quiet", "hold":
            return ("Pause", "Do you really need \(appName) right now?")
        default:
            return ("Take a moment", "Take a slow breath in and out before opening \(appName).")
        }
    }
}
