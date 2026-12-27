import Foundation
import WebKit

// MARK: - Actions - WebKit

extension BrowserCredentialContentBridge: WebKitScriptBridge {
    static let contentWorld = WKContentWorld.world(name: "com.pauldavis.crest.credentials")
    static let runsInMainFrameOnly = false
}
