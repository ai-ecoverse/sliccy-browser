import WebKit

@MainActor
enum BrowserUserActivityBridge: WebKitScriptBridge {
    static let messageHandlerName = "crestUserActivity"
    static let contentWorld = WKContentWorld.world(
        name: "com.pauldavis.crest.user-activity"
    )
    static let runsInMainFrameOnly = false

    static let source = BrowserPageScript("user-activity").source
}
