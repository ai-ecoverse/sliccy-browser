import Foundation

/// Whether a hidden sidebar floats over the page for a moment when a shortcut
/// moves the window to another Space, so the person sees where they landed.
enum SidebarSpaceShortcutRevealPreference {
    /// The stored choice, for code that has no view to read it through.
    @MainActor
    static var isEnabled: Bool {
        BrowserDeviceAppearanceStore.shared.revealsSidebarOnSpaceShortcut
    }
}
