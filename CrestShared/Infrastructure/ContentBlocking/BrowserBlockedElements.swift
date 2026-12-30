import Foundation

/// What the person blocked with Block Element on one page's site, and showing
/// it again: the core drops the site's rules from the person's filters, and
/// once the filters the page's engine uses are without them the page reloads
/// to show what they hid.
@MainActor
struct BrowserBlockedElements {
    // MARK: - Variables

    let core: CrestCore
    let pageURL: URL?
    /// The engine the page runs on; nil without a page.
    let engine: EngineKind?

    /// Whether the person blocked anything on the page's site.
    var exist: Bool {
        guard let address = webAddress else { return false }
        return (try? core.query(PageBlocksElements(pageURL: address))) ?? false
    }

    private var webAddress: String? {
        guard let pageURL, pageURL.webScheme != nil else { return nil }
        return pageURL.absoluteString
    }

    // MARK: - Actions - Showing

    /// Shows what the person blocked on the site again: the core drops the
    /// site's rules and says when its filters are without them, `refresh` puts
    /// the converted rules in force for an engine that applies those, and
    /// `reload` shows the page anew.
    func show(refresh: () async -> Void, reload: () -> Void) async {
        guard exist, let address = webAddress, let engine else { return }
        await core.unblockElements(UnblockElements(requestID: UUID(), pageURL: address, engine: engine))
        if engine.appliesContentRules { await refresh() }
        reload()
    }
}
