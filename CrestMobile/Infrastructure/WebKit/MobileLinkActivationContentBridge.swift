import Dispatch
import Observation
import UIKit
import UniformTypeIdentifiers
import WebKit

/// Reports a press on a link with its geometry, and when it began, was held,
/// ended or was cancelled, so a held press opens Peek from the link. The page
/// is the press's one clock: a press Crest heard is held once it lasts long
/// enough, and from then the click that ends it doesn't follow the link. A
/// press Crest never heard, such as one in a popup page whose messages Crest
/// refuses, keeps its click. While a link is held, it neither selects text nor
/// shows the system's link callout. Images and every other element keep
/// WebKit's own menus.
@MainActor
enum MobileLinkActivationContentBridge: WebKitScriptBridge {
    static let messageHandlerName = "crestLinkActivation"
    static let contentWorld = WKContentWorld.world(
        name: "com.pauldavis.crest.link-activation"
    )
    static let runsInMainFrameOnly = false

    static let source = BrowserPageScript("link-activation").source

    /// Tells the script in `frame` that Crest heard the press `pressID`, so the
    /// press may be held and open Peek.
    static func heardPress(_ pressID: String, in webView: WKWebView, frame: WKFrameInfo) {
        webView.callAsyncJavaScript(
            "globalThis.__crestLinkPressHeard?.(pressID)",
            arguments: ["pressID": pressID], in: frame, in: contentWorld, completionHandler: nil)
    }
}
