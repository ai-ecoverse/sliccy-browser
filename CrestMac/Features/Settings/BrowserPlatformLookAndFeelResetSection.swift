import SwiftUI

/// The desktop's Reset All: the core's appearance choices, plus the Dock icon,
/// the custom icon's colors and the icons' appearance.
struct BrowserPlatformLookAndFeelResetSection: View {
    let resetAppearance: () -> Void

    var body: some View {
        BrowserLookAndFeelResetFooter(resetAppearance: resetAppearance) {
            BrowserMacDockTile.shared.resetIcon()
            BrowserMacDockTile.shared.keep(.system)
        }
    }
}
