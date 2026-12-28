import SwiftUI

/// What a widget's card holds, without the card: the deck lays it on its
/// card, and a widget's flyout on the flyout's surface.
struct BrowserSidebarWidgetCardContent: View {
    let instance: BrowserSidebarWidgetInstance
    let perform: (BrowserSidebarWidgetAction, BrowserSidebarWidgetID) -> Void
    let activateMediaSession: (BrowserTabRuntimeAssignment) -> Void
    let ownerFaviconData: (BrowserTabRuntimeAssignment) -> Data?

    var body: some View {
        switch instance.presentation {
        case .nowPlaying(let session):
            BrowserNowPlayingSidebarWidget(
                instance: instance,
                session: session,
                faviconData: ownerFaviconData(session.owner),
                perform: perform,
                activate: activateMediaSession
            )
        case .softwareUpdate(let update):
            BrowserSoftwareUpdateSidebarWidget(
                instance: instance,
                update: update,
                perform: perform
            )
        }
    }
}
