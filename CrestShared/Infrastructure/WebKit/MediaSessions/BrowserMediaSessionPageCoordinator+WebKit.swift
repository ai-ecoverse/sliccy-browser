import Foundation
import WebKit

extension BrowserMediaSessionPageCoordinator {
    /// Binds a WebKit page, whose Media Session bridge Crest runs in the page.
    convenience init(
        webView: WKWebView,
        page: CorePage,
        store: BrowserMediaSessionStore,
        owner: @escaping @MainActor () -> BrowserTabRuntimeAssignment?,
        ownerTitle: @escaping @MainActor () -> String?
    ) {
        self.init(
            owning: BrowserWebKitMediaSessionTransport(webView: webView), page: page, store: store,
            owner: owner, ownerTitle: ownerTitle)
    }

    /// A bridge message, accepted only from this coordinator's own web view.
    func receive(_ message: WKScriptMessage) {
        guard let transport = ownedTransport as? BrowserWebKitMediaSessionTransport,
            message.webView === transport.webView
        else { return }
        receive(message.body, isMainFrame: message.frameInfo.isMainFrame)
    }
}
