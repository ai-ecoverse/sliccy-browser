import Foundation
import WebKit

/// Observes the result of top-level document calls to WebKit's native
/// `window.open` without deciding whether a window is allowed or creating one.
/// WebKit remains the sole popup policy engine and accepted requests continue to
/// `WKUIDelegate`, where `BrowserPopupCoordinator` preserves opener semantics.
@MainActor
enum BrowserBlockedPopupContentBridge: WebKitScriptBridge {
    static let messageHandlerName = "crestBlockedPopup"
    static let contentWorld = WKContentWorld.page
    static let runsInMainFrameOnly = true

    /// The smallest page-world seam capable of seeing WebKit's rejected result.
    /// A `Proxy` keeps the native callable as the invocation target while
    /// forwarding every argument, receiver, return value, exception, and
    /// allowed `WindowProxy` unchanged.
    static let source = BrowserPageScript("blocked-popup").source
}
