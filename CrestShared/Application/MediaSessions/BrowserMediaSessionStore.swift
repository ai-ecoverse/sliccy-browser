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
final class BrowserMediaSessionStore: BrowserSidebarWidgetEventSource {
    // MARK: - Types

    private final class WeakEndpoint {
        weak var value: (any BrowserMediaSessionEndpoint)?

        init(_ value: any BrowserMediaSessionEndpoint) {
            self.value = value
        }
    }

    // MARK: - Variables

    let kindID = BrowserSidebarWidgetKindID.nowPlaying
    private(set) var sessions: [BrowserMediaSessionSnapshot] = []

    /// What the sidebar deck currently shows: every session except the ones
    /// whose card the person hid.
    var widgetInstances: [BrowserSidebarWidgetInstance] {
        sessions.filter { !$0.isHidden }.map { session in
            var actions: Set<BrowserSidebarWidgetAction> = [.activateOwner, .dismissMediaSession]
            if Self.exposesMuteControl(session) { actions.insert(.toggleMute) }
            actions.formUnion(session.availableActions.map(BrowserSidebarWidgetAction.mediaSession))
            return BrowserSidebarWidgetInstance(
                id: BrowserSidebarWidgetID(kindID: kindID, instanceID: session.id.id),
                orderingOrdinal: session.orderingOrdinal,
                presentation: .nowPlaying(session),
                availableActions: actions
            )
        }
    }

    @ObservationIgnored private let core: CrestCore
    /// Each page that can hold a session, by page.
    @ObservationIgnored private var endpoints: [UUID: WeakEndpoint] = [:]
    @ObservationIgnored private var subscribers: [UUID: AsyncStream<[BrowserSidebarWidgetInstance]>.Continuation] = [:]
    @ObservationIgnored private var publishedInstances: [BrowserSidebarWidgetInstance] = []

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

    func events() -> AsyncStream<[BrowserSidebarWidgetInstance]> {
        let subscriberID = UUID()
        let (stream, continuation) = AsyncStream<[BrowserSidebarWidgetInstance]>.makeStream(
            bufferingPolicy: .bufferingNewest(1))
        subscribers[subscriberID] = continuation
        continuation.onTermination = { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in
                self?.subscribers.removeValue(forKey: subscriberID)
            }
        }
        continuation.yield(widgetInstances)
        return stream
    }

    /// Takes the sessions again as the core and their pages have them now.
    func refresh() {
        let current = core.state.mediaSessions.sessions.enumerated().compactMap { place, session in
            endpoint(of: session.pageID).flatMap {
                BrowserMediaSessionSnapshot(session, at: UInt64(place), endpoint: $0)
            }
        }
        guard current != sessions else { return }
        sessions = current
        let instances = widgetInstances
        guard instances != publishedInstances else { return }
        publishedInstances = instances
        for continuation in subscribers.values {
            continuation.yield(instances)
        }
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

    func perform(_ action: BrowserSidebarWidgetAction, on instanceID: BrowserSidebarWidgetID) {
        guard instanceID.kindID == kindID, let session = sessions.first(where: { $0.id.id == instanceID.instanceID })
        else { return }
        action.perform(on: self, session: session)
    }

    func dismissCard(of session: BrowserMediaSessionSnapshot) {
        _ = try? core.send(HideMediaSession(pageID: session.id.pageID, document: session.id.documentIdentifier))
    }

    func toggleMute(of session: BrowserMediaSessionSnapshot) {
        setMuted(!session.isMuted, session)
    }

    func perform(_ action: MediaSessionAction, on session: BrowserMediaSessionSnapshot) {
        guard session.availableActions.contains(action) else { return }
        endpoint(of: session.id.pageID)?.perform(action, documentIdentifier: session.id.documentIdentifier)
    }

    private func setMuted(_ muted: Bool, _ session: BrowserMediaSessionSnapshot) {
        guard Self.exposesMuteControl(session) else { return }
        endpoint(of: session.id.pageID)?.setMuted(muted, documentIdentifier: session.id.documentIdentifier)
    }

    /// Muting addresses page media elements directly, so the control belongs to
    /// any session whose playback Crest has actually observed, not to the set of
    /// Media Session action handlers the page happens to register.
    private static func exposesMuteControl(_ session: BrowserMediaSessionSnapshot) -> Bool {
        session.playbackState != .none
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
