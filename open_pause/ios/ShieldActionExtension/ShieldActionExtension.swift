// ShieldActionExtension.swift  (target: ShieldActionExtension)
//
// Route A: what the two shield buttons do.
//   Primary   "Go back"  -> .close: dismisses the shield, the user lands on the Home Screen.
//   Secondary "Continue" -> lift the shield for this app, then schedule a re-shield.
//
// There is no supported way for a shield button to open our own app (ShieldActionResponse is
// only .none / .defer / .close), so rich styles (breathing, hold, intent...) are not possible
// here; that is what the Shortcuts route is for.
//
// Known limit (from Apple forum reports, unverified): DeviceActivity schedules must be at least
// 15 minutes long, so the shield cannot come back sooner than that after "Continue". The
// Android grace window (30 s - 5 min) therefore does not map 1:1 on this route.
// NOT compiled or run yet. See ios/IOS_SETUP.md.

import DeviceActivity
import FamilyControls
import ManagedSettings

class ShieldActionExtension: ShieldActionDelegate {
    private let settings = ManagedSettingsStore()

    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        let key = SharedStore.key(for: application)
        switch action {
        case .primaryButtonPressed:
            SharedStore.shared.record(key, "WENT_BACK")
            completionHandler(.close)
        case .secondaryButtonPressed:
            SharedStore.shared.record(key, "CONTINUED")
            unlock { settings.shield.applications?.remove(application) }
            // `.none` closes the shield; the removed token lets the app open on the next launch
            // attempt. (Some iOS versions need `.defer`; check on a device.)
            completionHandler(.none)
        @unknown default:
            completionHandler(.close)
        }
    }

    override func handle(action: ShieldAction, for webDomain: WebDomain,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(action == .primaryButtonPressed ? .close : .none)
    }

    override func handle(action: ShieldAction, for category: ActivityCategory,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(action == .primaryButtonPressed ? .close : .none)
    }

    /// Runs [lift], then asks DeviceActivity to call the monitor extension when the pause is
    /// over so it can put the shield back.
    private func unlock(_ lift: () -> Void) {
        lift()
        let store = SharedStore.shared
        // 15 minutes is the shortest interval DeviceActivity reportedly accepts.
        let minutes = max(15, Int((Double(store.graceSeconds) / 60).rounded(.up)))
        let now = Date()
        let end = now.addingTimeInterval(Double(minutes) * 60)
        store.setUnlockUntil("any", end)

        let cal = Calendar.current
        let schedule = DeviceActivitySchedule(
            intervalStart: cal.dateComponents([.hour, .minute, .second], from: now),
            intervalEnd: cal.dateComponents([.hour, .minute, .second], from: end),
            repeats: false)
        do {
            try DeviceActivityCenter().startMonitoring(DeviceActivityName("openpause.unlock"), during: schedule)
        } catch {
            // Fail safe for the user's intent: re-shield on the next app launch (see
            // OpenPauseChannel.applyShield), instead of leaving the app unprotected forever.
        }
    }
}
