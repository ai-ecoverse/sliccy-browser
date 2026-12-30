import Foundation
import Observation

/// The page behind a session, for what the core leaves with the platform: the
/// tab it belongs to as Crest names it, its artwork, and the way to its engine.
@MainActor
protocol BrowserMediaSessionEndpoint: AnyObject {
    var owner: BrowserTabRuntimeAssignment? { get }
    var ownerTitle: String? { get }
    /// The artwork the page's document `documentIdentifier` last reported.
    func artwork(of documentIdentifier: String) -> Data?
    /// Has the engine report the document the page shows now.
    func activateDocument()
    func perform(_ action: MediaSessionAction, documentIdentifier: String)
    func setMuted(_ muted: Bool, documentIdentifier: String)
}

/// The media sessions the sidebar and the tabs show: the ones the core
/// publishes, in its order, each with the artwork, the owner and the engine of
/// its page. Which reports count, which sessions are shown and when a hidden
/// card returns are the core's to say.
@Observable
@MainActor
final class BrowserMediaSessionStore {
    // MARK: - Types

    private final class WeakEndpoint {
        weak var value: (any BrowserMediaSessionEndpoint)?

        init(_ value: any BrowserMediaSessionEndpoint) {
            self.value = value
        }
    }

    // MARK: - Variables

    /// The sessions in the core's order, with the ones whose card the person
    /// hid.
    private(set) var sessions: [BrowserMediaSessionSnapshot] = []
    /// Runs when `sessions` changed.
    @ObservationIgnored var sessionsDidChange: (() -> Void)?

    @ObservationIgnored private let core: CrestCore
    /// Each page that can hold a session, by page.
    @ObservationIgnored private var endpoints: [UUID: WeakEndpoint] = [:]

    // MARK: - Initializers

    init(core: CrestCore) {
        self.core = core
        core.follow(MediaSessionsChanged.self, owner: self) { [weak self] _ in self?.refresh() }
        core.follow(PageDocumentChanged.self, owner: self) { [weak self] change in
            guard let self, let endpoint = endpoint(of: change.pageID) else { return }
            if change.isNew { endpoint.activateDocument() }
            refresh()
        }
    }

    // MARK: - Actions - Pages

    /// Follows the page `pageID` names through `endpoint`, until it is
    /// released or another takes its place.
    func register(_ endpoint: any BrowserMediaSessionEndpoint, for pageID: UUID) {
        endpoints = endpoints.filter { $0.value.value != nil }
        endpoints[pageID] = WeakEndpoint(endpoint)
    }

    func release(_ endpoint: any BrowserMediaSessionEndpoint, of pageID: UUID) {
        guard endpoints[pageID]?.value === endpoint else { return }
        endpoints[pageID] = nil
        refresh()
    }

    /// Passes on what the page's document reports, all but its artwork.
    func report(_ event: BrowserMediaSessionPageEvent, of pageID: UUID) {
        _ = try? core.send(
            ReportMediaSession(
                pageID: pageID, document: event.documentIdentifier, sequence: event.sequence, location: event.location,
                active: event.hasActiveSession && !event.isInvalidated, title: event.title, artist: event.artist,
                album: event.album, playback: event.playbackState, audible: event.isAudible, muted: event.isMuted,
                actions: Array(event.availableActions)))
        // The core publishes nothing for a report that brings only artwork.
        refresh()
    }

    private func endpoint(of pageID: UUID) -> (any BrowserMediaSessionEndpoint)? {
        endpoints[pageID]?.value
    }

    // MARK: - Actions - Publishing

    /// Takes the sessions again as the core and their pages have them now.
    func refresh() {
        let current = core.state.mediaSessions.sessions.enumerated().compactMap { place, session in
            endpoint(of: session.pageID).flatMap {
                BrowserMediaSessionSnapshot(session, at: UInt64(place), endpoint: $0)
            }
        }
        guard current != sessions else { return }
        sessions = current
        sessionsDidChange?()
    }

    // MARK: - Actions - Tabs

    /// The session the tab's page holds, or nil while it holds none. Hiding
    /// its card does not hide it. Reading it observes the sessions.
    func session(of owner: BrowserTabRuntimeAssignment) -> BrowserMediaSessionSnapshot? {
        sessions.first { $0.owner == owner }
    }

    /// Mutes or unmutes the tab's session, where Crest has observed its
    /// playback.
    func setMuted(_ muted: Bool, of owner: BrowserTabRuntimeAssignment) {
        guard let session = session(of: owner) else { return }
        setMuted(muted, session)
    }

    // MARK: - Actions - Cards

    func dismissCard(of session: BrowserMediaSessionSnapshot) {
        _ = try? core.send(HideMediaSession(pageID: session.id.pageID, document: session.id.documentIdentifier))
    }

    func perform(_ action: MediaSessionAction, on session: BrowserMediaSessionSnapshot) {
        guard session.availableActions.contains(action) else { return }
        endpoint(of: session.id.pageID)?.perform(action, documentIdentifier: session.id.documentIdentifier)
    }

    /// Mutes or unmutes `session`. Muting addresses page media elements
    /// directly, so it works for any session whose playback Crest has
    /// observed, whatever Media Session actions its page handles.
    func setMuted(_ muted: Bool, _ session: BrowserMediaSessionSnapshot) {
        guard session.playbackState != .none else { return }
        endpoint(of: session.id.pageID)?.setMuted(muted, documentIdentifier: session.id.documentIdentifier)
    }
}

extension BrowserMediaSessionSnapshot {
    /// The core's `session` with what its page adds, or nil for a page no tab
    /// owns.
    @MainActor
    fileprivate init?(_ session: MediaSessionState, at place: UInt64, endpoint: any BrowserMediaSessionEndpoint) {
        guard let owner = endpoint.owner else { return nil }
        self.init(
            id: BrowserMediaSessionID(pageID: session.pageID, documentIdentifier: session.document),
            owner: owner, ownerTitle: endpoint.ownerTitle, title: session.title, artist: session.artist,
            album: session.album, artworkData: endpoint.artwork(of: session.document),
            playbackState: session.playback, isAudible: session.audible, isMuted: session.muted,
            availableActions: Set(session.actions), orderingOrdinal: place, isHidden: session.isHidden,
            status: session.status)
    }
}
