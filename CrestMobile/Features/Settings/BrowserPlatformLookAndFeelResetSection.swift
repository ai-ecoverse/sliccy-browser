import SwiftUI
import UIKit

/// Touch's Reset All: the core's appearance choices, plus the Home Screen icon.
struct BrowserPlatformLookAndFeelResetSection: View {
    let resetAppearance: () -> Void

    var body: some View {
        BrowserLookAndFeelResetFooter(resetAppearance: resetAppearance) {
            guard UIApplication.shared.alternateIconName != nil else { return }
            Task { @MainActor in
                guard (try? await UIApplication.shared.setAlternateIconName(nil)) != nil else { return }
                NotificationCenter.default.post(name: BrowserPlatformCurrentAppIcon.didChange, object: nil)
            }
        }
    }
}
