import WebKit

/// The script bridges a page installed, whose handlers it takes back when it
/// ends. A popup shares its opener's user content controller, which has the
/// opener's bridges: installing one twice throws, and removing one would
/// silence it for the opener too, so a popup installs and removes none.
@MainActor
final class WebKitScriptBridges {
    // MARK: - Variables

    /// The page's own controller, or nil for a popup.
    private let userContentController: WKUserContentController?
    private var installed: [any WebKitScriptBridge.Type] = []

    // MARK: - Initializers

    init(page: WebKitEnginePage) {
        userContentController =
            page.ownsUserContentController ? page.webView.configuration.userContentController : nil
    }

    // MARK: - Actions - Installing

    /// Installs `bridge` once, whose messages `receive` hears.
    func install(
        _ bridge: any WebKitScriptBridge.Type, receive: @escaping @MainActor (WKScriptMessage) -> Void
    ) {
        guard let userContentController, !installed.contains(where: { $0 == bridge }) else { return }
        bridge.install(in: userContentController, receive: receive)
        installed.append(bridge)
    }

    func removeAll() {
        for bridge in installed {
            userContentController?.removeScriptMessageHandler(
                forName: bridge.messageHandlerName, contentWorld: bridge.contentWorld)
        }
        installed.removeAll()
    }
}
