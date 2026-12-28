import Foundation
import WebKit

/// Reports the link and image under the cursor to the app before WebKit builds its
/// web-content context menu.
///
/// macOS has no `contextMenuConfigurationForElement` — that delegate callback
/// is iOS only — and resolving the element from `rightMouseDown` races WebKit's
/// own hit test. The `contextmenu` DOM event does not race it: the web content
/// process dispatches the event first and only then answers the UI process with
/// the menu, and messages from one process arrive in the order it sent them.
///
/// The listener runs in the capture phase, before page script can cancel
/// propagation, and posts on *every* right-click — including one that found no
/// link, which is what keeps the previous capture from surviving into a menu
/// opened over plain content.
@MainActor
enum BrowserLinkContextContentBridge: WebKitScriptBridge {
    static let messageHandlerName = "crestLinkContext"
    static let contentWorld = WKContentWorld.world(
        name: "com.pauldavis.crest.link-context"
    )
    // A link inside an iframe opens the same menu as one in the main frame, so
    // every frame reports for itself.
    static let runsInMainFrameOnly = false

    static let source = BrowserPageScript("link-context").source
}
