import Foundation
import WebKit

/// Supplies the foreground Notifications API that public embedded WebKit does
/// not host itself. The bridge runs only in the main frame and native code
/// validates the frame, origin, Space decision, and system authorization again
/// before acting on any message.
@MainActor
enum BrowserHostedWebNotificationContentBridge: WebKitScriptBridge {
    static let messageHandlerName = "crestHostedNotifications"
    static let contentWorld = WKContentWorld.page
    static let runsInMainFrameOnly = true

    static let source = BrowserPageScript("hosted-notifications").source
}
