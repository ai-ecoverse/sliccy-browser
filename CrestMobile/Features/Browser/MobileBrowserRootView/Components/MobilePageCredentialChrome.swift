import SwiftUI

/// The credential prompt a page is presenting: an offer to fill a saved login,
/// or to save one.
struct MobilePageCredentialChrome: View {
    // MARK: - Variables

    let page: MobileBrowserPage
    let browser: BrowserStore
    let hasRoomBesideField: Bool

    @Environment(\.browserInteractionCapabilities) private var capabilities

    /// The fill request to show: on a phone, which offers in the strip above
    /// the keyboard, only the one the strip opened in full.
    private var shownFillRequest: BrowserCredentialFillRequest? {
        guard let request = page.credentialFillRequest, page.usesCredentialStrip else {
            return page.credentialFillRequest
        }
        // A password step filling the login chosen for it needs no offer.
        return request.id == page.credentialOfferRequestID || request.chosenCredentialID != nil ? request : nil
    }

    /// What the save prompt asks of the page it is over. This shell can hand a
    /// saved password on to the system's Passwords app, anchored on the window
    /// the page is living in at the moment the offer is made.
    private var savePort: BrowserCredentialSavePort {
        BrowserCredentialSavePort(
            page: page,
            offerToSystemPasswords: { [page, browser] candidate, title in
                try await BrowserSystemPasswordWriteThroughSystem.offer(
                    candidate: candidate,
                    title: title,
                    anchor: page.webView.window,
                    availability: browser.passwords.systemPasswordWriteThroughAvailability
                )
            }
        )
    }

    // MARK: - Actions - Drawing

    var body: some View {
        BrowserCredentialChrome(
            presentation: BrowserCredentialChromePresentation.resolve(
                saveCandidate: page.credentialSaveCandidate,
                fillRequest: shownFillRequest,
                autofillSaveCandidate: page.autofillSaveCandidate
            ),
            fillPort: BrowserCredentialFillPort(page: page, contentScale: page.pageZoom),
            savePort: savePort,
            browser: browser,
            capabilities: capabilities,
            hasRoomBesideField: hasRoomBesideField
        )
        .task(id: page.corePage.id) {
            page.installCredentialStrip(browser: browser)
        }
    }
}
