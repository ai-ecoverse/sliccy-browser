import Foundation

struct BrowserMediaSessionID: Hashable, Identifiable, Sendable {
    let pageID: UUID
    let documentIdentifier: String

    var id: String {
        "\(pageID.uuidString.lowercased()):\(documentIdentifier)"
    }
}

struct BrowserMediaSessionSnapshot: Equatable, Identifiable, Sendable {
    let id: BrowserMediaSessionID
    let owner: BrowserTabRuntimeAssignment
    /// The owning tab's Crest-visible name, including a reader-supplied custom
    /// title. This is intentionally independent of page playback metadata.
    let ownerTitle: String?
    let title: String?
    let artist: String?
    let album: String?
    let artworkData: Data?
    let playbackState: MediaPlaybackState
    let isAudible: Bool
    /// Every media element the page has surfaced is muted. Distinct from
    /// `isAudible`, which also goes false for paused or zero-volume playback.
    let isMuted: Bool
    let availableActions: Set<MediaSessionAction>
    let orderingOrdinal: UInt64
    /// The person hid the session's card. The session goes on, and so does its
    /// tab's mark.
    var isHidden = false
    /// What the tab's mark says about the sound its page plays, or nil while it
    /// plays none.
    var status: TabStatusKind?
}
