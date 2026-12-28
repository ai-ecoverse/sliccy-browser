import SwiftUI

/// What a site asks for, over its own page.
struct BrowserPagePermissionCard: View {
    // MARK: - Variables

    let request: BrowserPagePermissionController.Request
    let page: BrowserPage

    @State private var remembers = true

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserPageSiteCard(
            content: SiteControlsWaitingItem.Content(permission: request, page: page) { allows in
                page.sitePermissionRequests.answer(request, allows: allows, remembers: remembers)
            },
            remembers: $remembers)
    }
}
