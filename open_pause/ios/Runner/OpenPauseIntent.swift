// OpenPauseIntent.swift  (target: Runner)
//
// Route B (Shortcuts): the action the user adds to a "When <app> is opened" automation.
//
//  1. Automation fires when the target app opens and runs this intent.
//  2. If a launch pass is still valid (the user just continued), return silently: the target
//     app stays open.
//  3. Otherwise queue a pause in the App Group and continue in the foreground: Open Pause opens
//     and Flutter shows the pause screen (all eight styles).
//  4. When the user continues, SharedStore.grantLaunchPass is set and the target app is opened
//     by its URL scheme (see OpenPauseChannel.completePause); the automation fires again, finds
//     the pass in step 2 and lets it through.
//
// The `supportedModes` / `continueInForeground` shape follows a community write-up of the iOS 26
// App Intents API (not Apple documentation). It has NOT been compiled or run: expect to adjust
// the signature on the first real build. See ios/IOS_SETUP.md.

import AppIntents
import Foundation

/// Apps we know a URL scheme for. Keys must match iosKnownApps in ios_apps_body.dart.
enum KnownApp: String, AppEnum {
    case instagram, youtube, tiktok, facebook, x, snapchat, reddit, whatsapp, other

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "App"

    static let caseDisplayRepresentations: [KnownApp: DisplayRepresentation] = [
        .instagram: "Instagram",
        .youtube: "YouTube",
        .tiktok: "TikTok",
        .facebook: "Facebook",
        .x: "X (Twitter)",
        .snapchat: "Snapchat",
        .reddit: "Reddit",
        .whatsapp: "WhatsApp",
        .other: "Other (enter URL scheme)",
    ]

    var label: String {
        switch self {
        case .instagram: return "Instagram"
        case .youtube: return "YouTube"
        case .tiktok: return "TikTok"
        case .facebook: return "Facebook"
        case .x: return "X"
        case .snapchat: return "Snapchat"
        case .reddit: return "Reddit"
        case .whatsapp: return "WhatsApp"
        case .other: return "the app"
        }
    }

    /// Public URL schemes of the apps' own deep links. Verify each on a device before shipping.
    var scheme: String? {
        switch self {
        case .instagram: return "instagram://"
        case .youtube: return "youtube://"
        case .tiktok: return "snssdk1233://"
        case .facebook: return "fb://"
        case .x: return "twitter://"
        case .snapchat: return "snapchat://"
        case .reddit: return "reddit://"
        case .whatsapp: return "whatsapp://"
        case .other: return nil
        }
    }
}

@available(iOS 26.0, *)
struct PauseBeforeOpeningIntent: AppIntent {
    static let title: LocalizedStringResource = "Pause before opening"
    static let description = IntentDescription(
        "Shows your Open Pause screen before the app opens. Use it in a Shortcuts automation: When <app> is opened.")

    /// Run in the background when possible; only open Open Pause when a pause must be shown.
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]

    @Parameter(title: "App")
    var app: KnownApp

    @Parameter(title: "URL scheme (only for \"Other\")", description: "For example myapp://")
    var customScheme: String?

    func perform() async throws -> some IntentResult {
        let store = SharedStore.shared
        let key = app.rawValue

        // Not switched on, or the user just continued: let the app open.
        if !store.protectionEnabled || store.hasValidPass(key) { return .result() }
        if !store.monitored.contains(key) { return .result() }

        store.record(key, "SHOWN")
        store.setPending([
            "pkg": key,
            "label": app.label,
            "scheme": app.scheme ?? (customScheme ?? ""),
            "style": store.pickStyle(),
            "seconds": store.pauseSeconds,
            "alternative": store.alternativeText,
            "opensToday": store.countToday(key, "SHOWN"),
            "queuedAt": Date().timeIntervalSince1970,
        ])

        // Opens Open Pause. If the system refuses, fail open: the target app is not blocked.
        do {
            try await continueInForeground(alwaysConfirm: false)
        } catch {
            return .result()
        }
        return .result()
    }
}
