import SwiftUI

/// Does what the core asks of the app while no window of it has the hardware
/// keyboard, such as opening one.
@MainActor
final class MobileApplicationActionPerformer: MobileActionPerformer {
    // MARK: - Variables

    /// Opens a window, which only a view or a menu of the app can.
    var openWindow: OpenWindowAction?
    /// The commands of the window that has the keyboard, or nil while none
    /// does.
    var windowCommands: MobileCommandActions?

    /// The commands as they run now: in the window that has the keyboard, or
    /// in the app.
    var commands: MobileCommandActions {
        windowCommands ?? MobileCommandActions(performer: self)
    }

    // MARK: - Actions - Following

    /// Performs what the core asks of no window in particular from now on.
    func followApplication() {
        browser.core.follow(PlatformActionRequested.self, owner: self) { [weak self] requested in
            guard let self, requested.windowID == nil else { return }
            requested.action.perform(on: self)
        }
    }

    // MARK: - Actions - Windows

    override func openNormalWindow(_ value: OpenNormalWindow) {
        openWindow?(value: MobileWindowRequest())
    }

    // MARK: - Actions - Notices

    override func show(_ notice: BrowserNotice) {
        BrowserNoticeCenter.shared.post(notice)
    }
}
