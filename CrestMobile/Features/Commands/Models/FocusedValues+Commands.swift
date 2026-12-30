import SwiftUI

extension FocusedValues {
    /// The commands of the window that has the hardware keyboard.
    @Entry var mobileCommands: MobileCommandActions?
}

extension EnvironmentValues {
    /// The window's commands, for a control inside it that runs them on the
    /// page it shows, such as Site Controls.
    @Entry var mobileCommands: MobileCommandActions? = nil
    /// Opens an address in the window's private browsing, which the window
    /// scene owns; nil inside private browsing itself.
    @Entry var mobileOpenInPrivateBrowsing: (@MainActor (URL) -> Void)? = nil
}
