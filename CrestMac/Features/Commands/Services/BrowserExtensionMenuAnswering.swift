import Foundation

/// Does what a row of an extension's menu asks of the app. Only an engine that
/// runs extensions supplies one.
@MainActor
protocol BrowserExtensionMenuAnswering: AnyObject {
    /// Asks the person to confirm removing the extension from the Space.
    func confirmRemoval(of extensionID: String, spaceID: UUID)

    /// Opens the side panel of the extension whose menu opened last.
    func openMenuSidePanel()

    /// Closes the side panel of the extension whose menu opened last.
    func closeMenuSidePanel()
}
