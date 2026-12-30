import Foundation
import Observation

/// The sidebar's widget deck as the core has it: the cards, their order and
/// the one in front, shared by every Space and window. It tells the core what
/// the pages play and where the update stands, and performs what a card
/// offers on the page or the updater behind it.
@Observable
@MainActor
final class BrowserSidebarWidgets {
    // MARK: - Variables

    private(set) var deck = SidebarWidgetDeck(cards: [], insertions: [], selectedID: nil)

    /// The card in front.
    var front: SidebarWidgetCard? { deck.cards.first { $0.id == deck.selectedID } }

    @ObservationIgnored private let media: BrowserMediaSessionStore
    @ObservationIgnored private let updater: (any BrowserSidebarWidgetUpdater)?
    @ObservationIgnored private let preferences: BrowserAppPreferenceStore

    // MARK: - Initializers

    init(
        core: CrestCore, media: BrowserMediaSessionStore, updater: (any BrowserSidebarWidgetUpdater)? = nil,
        preferences: BrowserAppPreferenceStore = .shared
    ) {
        self.media = media
        self.updater = updater
        self.preferences = preferences
        media.sessionsDidChange = { [weak self] in self?.refresh() }
        updater?.sidebarWidgetDidChange = { [weak self] in self?.refresh() }
        core.follow(AppPreferencesChanged.self, owner: self) { [weak self] _ in self?.refresh() }
        refresh()
    }

    // MARK: - Actions - Deck

    /// Brings the card `id` names to the front.
    func select(_ id: String) {
        guard id != deck.selectedID else { return }
        refresh(requesting: id)
    }

    private func refresh(requesting id: String? = nil) {
        let next = try? CrestCore.answer(
            SidebarWidgets(
                platform: .current, isPrivate: false, preferences: preferences.preferences,
                media: media.sessions.map(SidebarWidgetMedia.init), update: updater?.sidebarWidget,
                previousInsertions: deck.insertions, selectedID: deck.selectedID, requestedID: id))
        guard let next, next != deck else { return }
        deck = next
    }

    // MARK: - Actions - Cards

    /// The session of the page `card` shows playing, with its tab and its
    /// artwork. Reading it observes the sessions.
    func session(of card: NowPlayingWidgetCard) -> BrowserMediaSessionSnapshot? {
        media.sessions.first { $0.id.pageID == card.pageID && $0.id.documentIdentifier == card.document }
    }

    /// Performs `action`, which `card` offers, while the deck still holds the
    /// card.
    func perform(_ action: SidebarWidgetAction, on card: SidebarWidgetCard) {
        guard deck.cards.contains(where: { $0.id == card.id }) else { return }
        action.visit(
            with: BrowserSidebarWidgetActionPerformer(
                media: media, session: card.media.flatMap(session), updater: updater))
    }
}

extension SidebarWidgetMedia {
    fileprivate init(_ session: BrowserMediaSessionSnapshot) {
        self.init(
            pageID: session.id.pageID, document: session.id.documentIdentifier, ordinal: session.orderingOrdinal,
            ownerTitle: session.ownerTitle, title: session.title, artist: session.artist, album: session.album,
            playback: session.playbackState, muted: session.isMuted, actions: Array(session.availableActions),
            dismissed: session.isHidden)
    }
}
