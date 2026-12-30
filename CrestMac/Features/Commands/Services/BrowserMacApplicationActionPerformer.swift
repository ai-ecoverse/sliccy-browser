import AppKit

/// Does what the core asks of the application while no browser window or Quick
/// Window has the keyboard, such as opening the first window or closing setup.
@MainActor
final class BrowserMacApplicationActionPerformer: BrowserMacActionPerformer {
    // MARK: - Variables

    override var nativeWindow: NSWindow? { NSApp.keyWindow }
    /// No window is in front to copy.
    override var sourceWindowID: UUID? { nil }

    // MARK: - Actions - Chrome

    /// The editor lies over a browser window: the one the person used, brought
    /// forward, or else a new one.
    override func presentLayoutEditor(_ value: PresentLayoutEditor) {
        windows?.performerBringingBrowserWindowForward()?.presentLayoutEditor(value)
    }

    // MARK: - Actions - Tabs of Crest's own

    /// Settings and Getting Started are tabs, which open in the browser window
    /// the person used, brought forward, or else in a new one.
    override func openSettings(_ value: OpenSettings) {
        windows?.performerBringingBrowserWindowForward()?.openSettings(value)
    }

    override func openGettingStarted(_ value: OpenGettingStarted) {
        windows?.performerBringingBrowserWindowForward()?.openGettingStarted(value)
    }

    // MARK: - Actions - Notices

    override func show(_ notice: BrowserNotice) {
        BrowserNoticeCenter.shared.post(notice)
    }
}
