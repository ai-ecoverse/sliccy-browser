import Foundation

extension SidebarWidgetCard {
    // MARK: - Variables

    /// What a small face titles the card: what plays, or where the update
    /// stands.
    var title: String { media?.title ?? update?.title ?? "" }
}

extension NowPlayingWidgetCard {
    // MARK: - Variables

    /// Play or pause, or nil where the page offers neither.
    var playback: SidebarWidgetAction? { transport.first(where: \.isProminent) }
}

extension SidebarWidgetAction {
    // MARK: - Variables

    /// The place of a transport control among the others. Play and pause share
    /// one, so the button turns from one into the other.
    var transportPlace: String { isProminent ? "playback" : name }
}
