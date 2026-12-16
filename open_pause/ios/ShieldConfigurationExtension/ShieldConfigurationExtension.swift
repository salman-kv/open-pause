// ShieldConfigurationExtension.swift  (target: ShieldConfigurationExtension)
//
// Route A: what Apple's system shield shows over a chosen app. Apple allows only a title, a
// subtitle, an icon, colours and two buttons: no animation, countdown or input. So the eight
// pause styles degrade to the text versions in ShieldCopy (SharedStore.swift).
//
// Button wording matches the Android screens: primary "Go back", secondary "Continue".
// NOT compiled or run yet. See ios/IOS_SETUP.md.

import ManagedSettings
import ManagedSettingsUI
import UIKit

class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    private let navy = UIColor(red: 0.06, green: 0.106, blue: 0.176, alpha: 1)
    private let green = UIColor(red: 0.506, green: 0.698, blue: 0.604, alpha: 1)

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(name: application.localizedDisplayName ?? "this app",
             key: application.token.map { SharedStore.key(for: $0) })
    }

    override func configuration(shielding application: Application,
                                in category: ActivityCategory) -> ShieldConfiguration {
        make(name: application.localizedDisplayName ?? category.localizedDisplayName ?? "this app",
             key: application.token.map { SharedStore.key(for: $0) })
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        make(name: webDomain.domain ?? "this site", key: nil)
    }

    override func configuration(shielding webDomain: WebDomain,
                                in category: ActivityCategory) -> ShieldConfiguration {
        make(name: webDomain.domain ?? "this site", key: nil)
    }

    private func make(name: String, key: String?) -> ShieldConfiguration {
        let store = SharedStore.shared
        // The system may ask for the configuration more than once per shield, so this count is
        // approximate on iOS (the Shortcuts route counts exactly).
        let opens = key.map { store.countToday($0, "SHOWN") + 1 } ?? 1
        if let key { store.record(key, "SHOWN") }

        let copy = ShieldCopy.make(style: store.pickStyle(), appName: name,
                                   alternative: store.alternativeText, opensToday: opens)
        return ShieldConfiguration(
            backgroundBlurStyle: .systemChromeMaterialDark,
            backgroundColor: navy,
            icon: UIImage(systemName: "pause.circle.fill"),
            title: .init(text: copy.title, color: .white),
            subtitle: .init(text: copy.subtitle, color: UIColor.white.withAlphaComponent(0.75)),
            primaryButtonLabel: .init(text: "Go back", color: navy),
            primaryButtonBackgroundColor: green,
            secondaryButtonLabel: .init(text: "Continue to \(name)", color: .white)
        )
    }
}
