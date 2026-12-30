import Foundation

/// The updater behind the software update card: where the update stands, and
/// what the card asks of it.
@MainActor
protocol BrowserSidebarWidgetUpdater: AnyObject {
    /// The update as the core reads it for the card, or nil while there is
    /// none.
    var sidebarWidget: SidebarWidgetUpdate? { get }
    /// Runs when `sidebarWidget` may have changed.
    var sidebarWidgetDidChange: (() -> Void)? { get set }

    func chooseAutomaticChecks(_ isEnabled: Bool)
    func installUpdate()
    func skipUpdate()
    func cancelCurrentOperation()
    func installAndRelaunchNow()
    func retryApplicationTermination()
    func acknowledge()
    func hide()
}
