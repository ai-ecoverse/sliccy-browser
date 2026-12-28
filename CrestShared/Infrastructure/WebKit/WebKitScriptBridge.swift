import WebKit

/// A script that runs from the start of a WebKit page's documents and posts to
/// Crest: the name its messages arrive under, the world it runs in and which
/// frames run it.
@MainActor
protocol WebKitScriptBridge {
    static var messageHandlerName: String { get }
    static var contentWorld: WKContentWorld { get }
    static var runsInMainFrameOnly: Bool { get }
    static var source: String { get }
}

extension WebKitScriptBridge {
    // MARK: - Actions - Installing

    /// Installs the bridge in every document `userContentController` serves.
    /// The controller keeps `receive`, which hears the bridge's messages.
    static func install(
        in userContentController: WKUserContentController,
        receive: @escaping @MainActor (WKScriptMessage) -> Void
    ) {
        userContentController.add(
            BrowserScriptMessageProxy(receive: receive), contentWorld: contentWorld, name: messageHandlerName)
        userContentController.addUserScript(
            WKUserScript(
                source: source, injectionTime: .atDocumentStart, forMainFrameOnly: runsInMainFrameOnly,
                in: contentWorld))
    }
}
