import WebKit

@MainActor
enum BrowserLinkDragContentBridge {
    static let name = "crestLinkDrag"
    static let world = WKContentWorld.world(name: "com.pauldavis.crest.link-drag")

    static func install(in controller: WKUserContentController) {
        controller.add(
            BrowserScriptMessageProxy { message in
                (message.webView as? BrowserDesktopWebView)?.linkDrag?.receive(message)
            },
            contentWorld: world, name: name
        )
        controller.addUserScript(
            WKUserScript(
                source: source, injectionTime: .atDocumentStart,
                forMainFrameOnly: false, in: world
            ))
    }

    static let source = BrowserPageScript("link-drag").source
}
