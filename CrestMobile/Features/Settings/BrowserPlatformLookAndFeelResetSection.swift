import SwiftUI
import UIKit

/// Touch's Reset All: the shared choices, plus Space page motion, the sidebar
/// highlight's and the Home Screen icon.
struct BrowserPlatformLookAndFeelResetSection: View {

    var resetAppearance: (() -> Void)? = nil

    var body: some View {
        BrowserLookAndFeelResetFooter(resetAppearance: resetAppearance) {
            BrowserDeviceAppearanceStore.shared.animatesSpacePages = SpacePageMotionPreference.defaultValue
            BrowserDeviceAppearanceStore.shared.animatesTabSelection = AppearanceSwitch.animatesTabSelection.standard
            guard UIApplication.shared.alternateIconName != nil else { return }
            Task { @MainActor in
                guard (try? await UIApplication.shared.setAlternateIconName(nil)) != nil else { return }
                NotificationCenter.default.post(name: BrowserPlatformCurrentAppIcon.didChange, object: nil)
            }
        }
    }
}
