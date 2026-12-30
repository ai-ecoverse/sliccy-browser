import SwiftUI

struct BrowserNativeWindowControlsBridge: NSViewRepresentable {
    let isVisible: Bool
    /// The sidebar card, which carries the window's buttons while
    /// `carriesControls` says so: they keep their place on it however it
    /// moves. Nil where no sidebar card stands in the window.
    var anchor: BrowserWindowControlsAnchor?
    var carriesControls = false
    /// Hears when the window starts to leave full screen, and when it has left
    /// with its toolbar showing again.
    var leavingFullScreenChanged: (Bool) -> Void = { _ in }
    /// Hears how much of the window's top the system's title bar and the menu
    /// bar cover in full screen, or 0 while they don't show there.
    var titleBarCoverChanged: (CGFloat) -> Void = { _ in }

    func makeNSView(context: Context) -> BrowserNativeWindowControlsHostView {
        let view = BrowserNativeWindowControlsHostView()
        view.leavingFullScreenChanged = leavingFullScreenChanged
        view.titleBarCoverChanged = titleBarCoverChanged
        view.configure(isVisible: isVisible, anchor: anchor, carriesControls: carriesControls)
        return view
    }

    func updateNSView(
        _ nsView: BrowserNativeWindowControlsHostView,
        context: Context
    ) {
        nsView.leavingFullScreenChanged = leavingFullScreenChanged
        nsView.titleBarCoverChanged = titleBarCoverChanged
        nsView.configure(isVisible: isVisible, anchor: anchor, carriesControls: carriesControls)
        nsView.applyBrowserChrome()
    }

    static func dismantleNSView(
        _ nsView: BrowserNativeWindowControlsHostView,
        coordinator: Void
    ) {
        nsView.restoreWindowChrome()
    }
}
