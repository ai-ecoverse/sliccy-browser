import SwiftUI

/// What a widget's view asks of the window it stands in: the deck its card
/// comes from, the tab that plays, and that tab's icon.
@MainActor
struct BrowserSidebarWidgetSource {
    // MARK: - Variables

    let widgets: BrowserSidebarWidgets?
    let showTab: (BrowserTabRuntimeAssignment) -> Void
    let faviconData: (BrowserTabRuntimeAssignment) -> Data?
    /// Whether a press acts. In the layout editor the widgets only stand for
    /// themselves.
    var acts = true

    // MARK: - Actions - Cards

    /// Performs `action`, which `card` offers.
    func perform(_ action: SidebarWidgetAction, on card: SidebarWidgetCard) {
        guard acts else { return }
        if action == .showTab {
            if let session = session(of: card) { showTab(session.owner) }
        } else {
            widgets?.perform(action, on: card)
        }
    }

    /// The artwork of what `card` shows playing, or nil without any.
    func artwork(of card: SidebarWidgetCard) -> Image? {
        session(of: card)?.artworkData.flatMap(BrowserSidebarWidgetArtwork.image)
    }

    /// The icon of the tab `card` shows playing.
    func favicon(of card: SidebarWidgetCard) -> Image? {
        session(of: card).flatMap { faviconData($0.owner) }.flatMap(BrowserSidebarWidgetArtwork.image)
    }

    private func session(of card: SidebarWidgetCard) -> BrowserMediaSessionSnapshot? {
        card.media.flatMap { widgets?.session(of: $0) }
    }
}
