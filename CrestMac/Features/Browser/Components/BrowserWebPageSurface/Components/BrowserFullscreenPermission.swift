import SwiftUI

/// What a page in full screen asks for its site, as a card over the page:
/// nothing of the window's shows around it for the site to ask from.
struct BrowserFullscreenPermission: View {
    // MARK: - Variables

    let page: BrowserPage

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(spacing: 0) {
            if let request = page.sitePermissionRequests.current {
                BrowserPagePermissionCard(request: request, page: page)
                    .id(request.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(motion, value: page.sitePermissionRequests.current?.id)
    }

    /// A card arriving presents; the last one answered dismisses.
    private var motion: Animation? {
        (page.sitePermissionRequests.current == nil ? CrestMotion.dismissal : CrestMotion.feedbackPresentation)
            .unlessReducingMotion(reduceMotion)
    }
}
