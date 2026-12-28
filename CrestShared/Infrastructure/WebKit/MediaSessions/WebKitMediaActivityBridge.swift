import Foundation
import WebKit

/// Tells WebKit's binding each time media in one of its pages, in any frame,
/// starts, stops or ends, so the page reports the media it runs to the core as
/// it changes. The message carries nothing: WebKit itself answers what the
/// page runs. It runs in a world of its own, which the page's scripts cannot
/// reach, and a popup that shares its opener's controller posts through the
/// opener's handler, which knows the popup by its web view.
@MainActor
enum WebKitMediaActivityBridge: WebKitScriptBridge {
    // MARK: - Static Variables

    static let messageHandlerName = "crestMediaActivity"
    static let contentWorld = WKContentWorld.world(name: "CrestMediaActivity")
    static let runsInMainFrameOnly = false

    /// Listens, in the capture phase, for the media events that start or end
    /// playback, and posts at most once per task however many arrive.
    static let source = BrowserPageScript("media-activity").source
}
