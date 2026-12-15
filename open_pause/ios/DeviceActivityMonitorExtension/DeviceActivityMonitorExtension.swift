// DeviceActivityMonitorExtension.swift  (target: DeviceActivityMonitorExtension)
//
// Route A: puts the shield back when a "Continue" pause is over. The system runs this extension
// in the background when the schedule from ShieldActionExtension ends.
//
// Reports (unverified) say intervalDidEnd may not fire for non-repeating schedules in some iOS
// versions. As a backstop the main app re-applies the shield whenever it opens.
// NOT compiled or run yet. See ios/IOS_SETUP.md.

import DeviceActivity
import FamilyControls
import ManagedSettings

class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    private let settings = ManagedSettingsStore()

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        guard activity.rawValue == "openpause.unlock" else { return }
        reshield()
    }

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
    }

    private func reshield() {
        let store = SharedStore.shared
        store.clearExpiredUnlocks()
        guard store.protectionEnabled, let sel = store.selection() else {
            settings.clearAllSettings()
            return
        }
        settings.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        settings.shield.applicationCategories = sel.categoryTokens.isEmpty
            ? nil : ShieldSettings.ActivityCategoryPolicy.specific(sel.categoryTokens)
        settings.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
    }
}
