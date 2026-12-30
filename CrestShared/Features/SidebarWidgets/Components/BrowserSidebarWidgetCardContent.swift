import SwiftUI

/// What a widget's card holds, without the card: the deck lays it on its
/// card, and a widget's flyout on the flyout's surface.
struct BrowserSidebarWidgetCardContent: View {
    let card: SidebarWidgetCard
    let source: BrowserSidebarWidgetSource

    var body: some View {
        if let media = card.media {
            BrowserNowPlayingSidebarWidget(card: card, media: media, source: source)
        } else if let update = card.update {
            BrowserSoftwareUpdateSidebarWidget(card: card, update: update, source: source)
        }
    }
}
