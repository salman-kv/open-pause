// OpenPauseChannel.swift  (target: Runner)
//
// iOS side of the `openpause/platform` MethodChannel (the same contract Android implements in
// PausePlatformPlugin.kt). Methods that make no sense on iOS return harmless defaults.
//
// NOT compiled or run yet: written on Windows without Xcode. See ios/IOS_SETUP.md.

import Flutter
import UIKit
import SwiftUI
import FamilyControls
import ManagedSettings

final class OpenPauseChannel {
    private let channel: FlutterMethodChannel
    private let store = SharedStore.shared
    private let shield = ManagedSettingsStore()

    /// URL scheme of the app the current pause is for (set from the queued pause).
    private var schemes: [String: String] = [:]

    init(messenger: FlutterBinaryMessenger) {
        channel = FlutterMethodChannel(name: "openpause/platform", binaryMessenger: messenger)
        channel.setMethodCallHandler { [weak self] call, result in
            self?.handle(call, result)
        }
        // Backstop for a monitor extension that did not fire: when the app starts and no
        // "Continue" pass is still running, make sure the shield is back on.
        store.clearExpiredUnlocks()
        if !store.hasActiveUnlock() { applyShield() }
    }

    private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        switch call.method {

        case "getPermissionStatus":
            // usageAccess == Screen Time authorization. Overlay/battery do not exist on iOS.
            result([
                "usageAccess": AuthorizationCenter.shared.authorizationStatus == .approved,
                "overlay": true,
                "notifications": true,
                "batteryUnrestricted": true,
            ])

        case "openUsageAccessSettings":
            // On iOS this asks for Screen Time access (shows Apple's own sheet).
            Task {
                do { try await AuthorizationCenter.shared.requestAuthorization(for: .individual) } catch {}
                result(nil)
            }

        case "openOverlaySettings", "openBatterySettings", "requestNotifications":
            result(nil)

        case "openAppInfo":
            DispatchQueue.main.async {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                result(nil)
            }

        case "getInstalledApps":
            result([])  // iOS cannot list installed apps

        case "getConfig":
            result(configMap())

        case "saveConfig":
            if let m = args["monitored"] as? [String] { store.monitored = Set(m) }
            if let v = args["pauseSeconds"] as? Int { store.pauseSeconds = v }
            if let v = args["graceSeconds"] as? Int { store.graceSeconds = v }
            if let v = args["pauseStyle"] as? String { store.pauseStyles = [v] }
            if let v = args["pauseStyles"] as? [String] { store.pauseStyles = v }
            if let v = args["accentColor"] as? Int { store.accentColor = v }
            if let v = args["pauseBackground"] as? String { store.pauseBackground = v }
            if let v = args["themeMode"] as? String { store.themeMode = v }
            if let v = args["breathPace"] as? String { store.breathPace = v }
            if let v = args["haptics"] as? Bool { store.haptics = v }
            if let v = args["reduceMotion"] as? Bool { store.reduceMotion = v }
            if let v = args["pauseLayout"] as? String { store.pauseLayout = v }
            if let v = args["imageDim"] as? Int { store.imageDim = v }
            if let v = args["imageBlur"] as? Bool { store.imageBlur = v }
            if let v = args["imageFit"] as? String { store.imageFit = v }
            if let v = args["imageZoom"] as? Int { store.imageZoom = v }
            if let v = args["imageX"] as? Int { store.imageX = v }
            if let v = args["imageY"] as? Int { store.imageY = v }
            if let v = args["showStats"] as? Bool { store.showStats = v }
            if let v = args["alternativeText"] as? String { store.alternativeText = v }
            applyShield()  // shield text depends on style/alternative
            result(configMap())

        case "setBackgroundImage":
            // The picked file comes from image_picker's temporary folder; keep our own copy.
            if let path = args["path"] as? String, store.importBackground(from: URL(fileURLWithPath: path)) {
                result(configMap())
            } else {
                result(FlutterError(code: "image", message: "Could not use that photo", details: nil))
            }

        case "clearBackgroundImage":
            store.clearBackground()
            result(configMap())

        case "startProtection":
            store.protectionEnabled = true
            applyShield()
            result(nil)

        case "stopProtection":
            store.protectionEnabled = false
            applyShield()
            result(nil)

        case "isProtectionRunning":
            result(store.protectionEnabled)

        case "getTodayStats":
            result(store.todayStats())

        case "clearData":
            store.clearEvents()
            result(nil)

        case "getPendingPause":
            if let p = store.takePending() {
                if let pkg = p["pkg"] as? String, let s = p["scheme"] as? String, !s.isEmpty {
                    schemes[pkg] = s
                }
                result(p)
            } else {
                result(nil)
            }

        case "completePause":
            let pkg = args["pkg"] as? String ?? ""
            let outcome = args["outcome"] as? String ?? "wentBack"
            let reason = args["reason"] as? String
            if outcome == "continued" {
                store.record(pkg, "CONTINUED", reason: reason)
                // Pass first, then open the target: its automation fires again and must see it.
                store.grantLaunchPass(pkg, seconds: store.graceSeconds)
                openTarget(pkg)
            } else {
                // iOS has no way to send the user "home" programmatically; they leave Open Pause
                // themselves (swipe home or switch app).
                store.record(pkg, "WENT_BACK")
            }
            result(nil)

        case "pickApps":
            presentPicker(result)

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: helpers

    private func configMap() -> [String: Any] {
        [
            "monitored": Array(store.monitored),
            "pauseSeconds": store.pauseSeconds,
            "graceSeconds": store.graceSeconds,
            "protectionEnabled": store.protectionEnabled,
            "pauseStyle": store.pauseStyle,
            "pauseStyles": store.pauseStyles,
            "accentColor": store.accentColor,
            "pauseBackground": store.pauseBackground,
            "themeMode": store.themeMode,
            "breathPace": store.breathPace,
            "haptics": store.haptics,
            "reduceMotion": store.reduceMotion,
            "pauseLayout": store.pauseLayout,
            "backgroundImage": store.backgroundImage,
            "imageDim": store.imageDim,
            "imageBlur": store.imageBlur,
            "imageFit": store.imageFit,
            "imageZoom": store.imageZoom,
            "imageX": store.imageX,
            "imageY": store.imageY,
            "showStats": store.showStats,
            "alternativeText": store.alternativeText,
            "screenTimeSelected": store.selectionCount(),
        ]
    }

    private func openTarget(_ pkg: String) {
        let raw = schemes[pkg] ?? KnownApp(rawValue: pkg)?.scheme ?? ""
        guard let url = URL(string: raw), !raw.isEmpty else { return }
        UIApplication.shared.open(url)
    }

    /// Shield the picked apps while protection is on; lift it when off.
    private func applyShield() {
        guard store.protectionEnabled, let sel = store.selection() else {
            shield.clearAllSettings()
            return
        }
        shield.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        shield.shield.applicationCategories = sel.categoryTokens.isEmpty
            ? nil : ShieldSettings.ActivityCategoryPolicy.specific(sel.categoryTokens)
        shield.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
    }

    private func presentPicker(_ result: @escaping FlutterResult) {
        Task { @MainActor in
            if AuthorizationCenter.shared.authorizationStatus != .approved {
                do { try await AuthorizationCenter.shared.requestAuthorization(for: .individual) }
                catch {
                    result(FlutterError(code: "auth", message: "Screen Time access was not granted.", details: nil))
                    return
                }
            }
            guard let top = Self.topViewController() else { result(nil); return }
            let host = UIHostingController(rootView: PickerSheet(
                initial: store.selection() ?? FamilyActivitySelection(),
                onDone: { [weak self] selection in
                    guard let self else { return }
                    self.store.saveSelection(selection)
                    self.applyShield()
                    top.dismiss(animated: true) { result(self.store.selectionCount()) }
                }))
            top.present(host, animated: true)
        }
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var vc = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
        while let next = vc?.presentedViewController { vc = next }
        return vc
    }
}

/// Apple's own app picker. Returns opaque tokens: names and icons are never visible to us.
private struct PickerSheet: View {
    @State var selection: FamilyActivitySelection
    let onDone: (FamilyActivitySelection) -> Void

    init(initial: FamilyActivitySelection, onDone: @escaping (FamilyActivitySelection) -> Void) {
        _selection = State(initialValue: initial)
        self.onDone = onDone
    }

    var body: some View {
        NavigationStack {
            FamilyActivityPicker(selection: $selection)
                .navigationTitle("Apps to pause")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { onDone(selection) }
                    }
                }
        }
    }
}
