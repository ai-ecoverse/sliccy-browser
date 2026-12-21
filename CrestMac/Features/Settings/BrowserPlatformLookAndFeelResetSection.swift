import SwiftUI

/// The desktop's Reset All: the shared choices, plus Space page motion and the
/// sidebar highlight's, the sidebar's hover area, hover delay and slide time,
/// whether it shows over a full-screen page or after a Space shortcut, and the
/// Dock icon, the custom icon's colors and the icons' appearance.
struct BrowserPlatformLookAndFeelResetSection: View {

    var resetAppearance: (() -> Void)? = nil

    var body: some View {
        BrowserLookAndFeelResetFooter(resetAppearance: resetAppearance) {
            BrowserDeviceAppearanceStore.shared.animatesSpacePages = SpacePageMotionPreference.defaultValue
            BrowserDeviceAppearanceStore.shared.animatesTabSelection = AppearanceSwitch.animatesTabSelection.standard
            BrowserDeviceAppearanceStore.shared.sidebarRevealWidth = SidebarRevealWidthPreference.defaultValue
            BrowserDeviceAppearanceStore.shared.sidebarRevealDelay = SidebarRevealDelayPreference.defaultValue
            BrowserDeviceAppearanceStore.shared.sidebarSlideDuration = BrowserSidebarSlide.defaultValue
            BrowserDeviceAppearanceStore.shared.revealsSidebarInFullScreen =
                SidebarFullscreenRevealPreference.defaultValue
            BrowserDeviceAppearanceStore.shared.revealsSidebarOnSpaceShortcut =
                SidebarSpaceShortcutRevealPreference.defaultValue
            BrowserMacDockTile.shared.resetIcon()
            BrowserMacDockTile.shared.keep(.standard)
        }
    }
}
