import Foundation

/// How a page's Media Session state reaches Crest and Crest's commands reach
/// the page. WebKit runs Crest's bridge in the page's own world
/// (`BrowserWebKitMediaSessionTransport`); an engine with a native media
/// session reports it and executes the commands itself.
@MainActor
protocol BrowserMediaSessionTransport: AnyObject {
    /// Starts reporting the current document under `documentIdentifier`.
    func activateMediaSession(documentIdentifier: String)
    func performMediaSessionAction(_ action: MediaSessionAction, documentIdentifier: String)
    func setMediaSessionMuted(_ muted: Bool, documentIdentifier: String)
}

/// Ties one resident page's engine to the media session store: it names the
/// engine the document the core says the page shows, passes on what the engine
/// reports of it, and takes the page's commands back to the engine. It accepts
/// only main-frame reports of that document, so nothing an earlier one says
/// late is heard.
@MainActor
final class BrowserMediaSessionPageCoordinator: BrowserMediaSessionEndpoint {
    // MARK: - Variables

    private weak var transport: (any BrowserMediaSessionTransport)?
    /// A transport built for this coordinator alone, which nothing else keeps.
    private(set) var ownedTransport: (any BrowserMediaSessionTransport)?
    private let page: CorePage
    private let store: BrowserMediaSessionStore
    private let findOwner: @MainActor () -> BrowserTabRuntimeAssignment?
    private let findOwnerTitle: @MainActor () -> String?
    /// The artwork last reported, and the document it belongs to.
    private var artwork: (documentIdentifier: String, data: Data)?
    /// The identity of the document the page left, which the state still names
    /// until the core's own for the new one arrives.
    private var departedDocument: String?

    /// The document on screen, or nil until the core has named it.
    private var documentIdentifier: String? {
        let named = page.state?.mediaDocument
        return named == departedDocument ? nil : named
    }

    var owner: BrowserTabRuntimeAssignment? { findOwner() }

    var ownerTitle: String? {
        findOwnerTitle().flatMap { $0.count <= BrowserMediaSessionPageEventDecoder.maximumTextLength ? $0 : nil }
    }

    // MARK: - Initializers

    init(
        transport: any BrowserMediaSessionTransport,
        page: CorePage,
        store: BrowserMediaSessionStore,
        owner: @escaping @MainActor () -> BrowserTabRuntimeAssignment?,
        ownerTitle: @escaping @MainActor () -> String?
    ) {
        self.transport = transport
        self.page = page
        self.store = store
        findOwner = owner
        findOwnerTitle = ownerTitle
        store.register(self, for: page.id)
    }

    /// Binds a transport this coordinator keeps alive, for an engine that
    /// builds one per page.
    convenience init(
        owning transport: any BrowserMediaSessionTransport,
        page: CorePage,
        store: BrowserMediaSessionStore,
        owner: @escaping @MainActor () -> BrowserTabRuntimeAssignment?,
        ownerTitle: @escaping @MainActor () -> String?
    ) {
        self.init(transport: transport, page: page, store: store, owner: owner, ownerTitle: ownerTitle)
        ownedTransport = transport
    }

    // MARK: - Actions - Documents

    /// Another document is about to take the page, before its engine reports so.
    /// WebKit's bridge runs beside the page's own scripts, so the new document
    /// must never be handed the identity of the one it replaces. It gets its
    /// own once the core's change names it.
    func willCommitDocument() {
        departedDocument = page.state?.mediaDocument
    }

    /// A move within the document keeps its session, which the engine reports
    /// again under the document's new address.
    func didCommitNavigation() {
        activateDocument()
    }

    func didFinishNavigation() {
        activateDocument()
    }

    func activateDocument() {
        guard let documentIdentifier else { return }
        transport?.activateMediaSession(documentIdentifier: documentIdentifier)
    }

    /// The person renamed the tab, which the engine knows nothing of.
    func ownerTitleDidChange() {
        store.refresh()
    }

    func prepareForRemoval() {
        store.release(self, of: page.id)
        transport = nil
        ownedTransport = nil
        artwork = nil
    }

    // MARK: - Actions - Reports

    func receive(_ body: Any, isMainFrame: Bool) {
        guard let event = BrowserMediaSessionPageEventDecoder.decode(body) else { return }
        receive(event, isMainFrame: isMainFrame)
    }

    /// A session event an engine reports in the model itself rather than as a
    /// page script's message body.
    func receive(_ event: BrowserMediaSessionPageEvent, isMainFrame: Bool) {
        guard isMainFrame, transport != nil, isCurrent(event.documentIdentifier) else { return }
        artwork = event.artworkData.map { (event.documentIdentifier, $0) }
        store.report(event, of: page.id)
    }

    func artwork(of documentIdentifier: String) -> Data? {
        artwork?.documentIdentifier == documentIdentifier ? artwork?.data : nil
    }

    // MARK: - Actions - Commands

    func perform(_ action: MediaSessionAction, documentIdentifier: String) {
        guard isCurrent(documentIdentifier) else { return }
        transport?.performMediaSessionAction(action, documentIdentifier: documentIdentifier)
    }

    /// Muting is an element property rather than a Media Session action, so it
    /// travels the same validated path as `perform`.
    func setMuted(_ muted: Bool, documentIdentifier: String) {
        guard isCurrent(documentIdentifier) else { return }
        transport?.setMediaSessionMuted(muted, documentIdentifier: documentIdentifier)
    }

    private func isCurrent(_ documentIdentifier: String) -> Bool {
        self.documentIdentifier == documentIdentifier
    }
}
