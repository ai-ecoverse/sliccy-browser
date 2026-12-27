import Foundation
import WebKit

/// Supplies Crest's standards-shaped Geolocation API. WebKit's site decision
/// delegate does not establish the host app's Core Location authorization, so
/// Crest owns both layers and never reports a site grant that macOS or iOS
/// cannot honor.
@MainActor
enum BrowserGeolocationContentBridge: WebKitScriptBridge {
    static let messageHandlerName = "crestGeolocation"
    static let contentWorld = WKContentWorld.page
    static let runsInMainFrameOnly = false

    static let source = BrowserPageScript("geolocation").source
}
