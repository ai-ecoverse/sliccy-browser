import WebKit

/// Lets a page that WebKit restored from saved history hear its own Back and
/// Forward. When a page moves within its document to an entry restored from
/// saved session state, WebKit sends `popstate` but no Navigation API
/// `navigate` event, so a site that routes on `navigate`, as Reddit does, keeps
/// showing the page it left while its address and history move back.
///
/// The bridge notices a `popstate` that no traverse announced and replays the
/// move as a replace to the same address, which the site's router intercepts
/// and renders. Its own listener, added after the site's, intercepts the
/// replay too, so the replay never reloads the page, and asks for no scroll or
/// focus change, so the page keeps the position WebKit restored and the focus
/// it set. A replace drops the entry's classic `history.state`, so an entry
/// that keeps some, as popstate routers do, is left as it is: those sites
/// render on `popstate` already.
///
/// It runs in a world of its own, which the page's scripts cannot reach, and
/// only in web views that restore saved history, where WebKit drops the event.
@MainActor
enum WebKitRestoredTraversalBridge {
    // MARK: - Static Variables

    static let contentWorld = WKContentWorld.world(name: "CrestRestoredTraversal")

    static let source = BrowserPageScript("restored-traversal").source

    // MARK: - Actions - Installing

    /// Installs the bridge in `userContentController`, before its web view
    /// restores saved history, so the restored document runs it from its start.
    static func install(in userContentController: WKUserContentController) {
        userContentController.addUserScript(
            WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: contentWorld))
    }
}
