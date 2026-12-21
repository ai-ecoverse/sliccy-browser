import SwiftUI

struct BrowserWebContentView: View {
    // MARK: - Static Variables

    /// How long a developer capture's confirmation stays on screen.
    private static let developerFeedbackDuration: Duration = .seconds(1.6)

    // MARK: - Variables

    let page: BrowserPage
    let browser: BrowserStore
    let pages: BrowserPagePool
    /// Whether a Quick Window shows the page, whose page commands always act
    /// on it; a browser window's pool names the page they act on.
    var isQuickWindowPage = false
    /// Which Spaces are locked. A browser window's page, or its Peek's, passes
    /// it to show what another of the window's pages asks to share.
    var spaceAccess: BrowserSpaceAccessController? = nil

    @Environment(\.browserWebFocusRestorationGate)
    private var browserFocusRestorationGate
    @Environment(\.browserWebFocusWindow) private var focusWindow
    @Environment(\.windowBarHostsDeveloperToolbar) private var windowBarHostsDeveloperToolbar

    var body: some View {
        VStack(spacing: 0) {

            GeometryReader { geometry in
                let layout = BrowserDeveloperViewportLayout(
                    viewport: page.developerViewport,
                    available: geometry.size
                )
                BrowserWebPageSurface(
                    page: page,
                    browser: browser,
                    pagePresentation: pagePresentation,
                    isPageActive: isQuickWindowPage || pages.commandPage === page,
                    focusRestorationGate: focusRestorationGate,
                    tabPlacement: { pages.shareTabPlacement(ofPage: $0, from: page) },
                    offersPage: { pages.offersToShare($0, from: page) },
                    goToSharingCounterpart: sharingCounterpartActivation,
                    offScreenShareRequest: offScreenShareRequest
                )
                .frame(width: layout.contentSize.width, height: layout.contentSize.height)
                .scaleEffect(layout.scale)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
            }
        }
        .modifier(
            BrowserPageToolbarHost {
                if isShownPage, !page.readerModeState.isActive, page.translation.showsToolbar {
                    BrowserTranslationToolbar(translation: page.translation)
                }
                if page.isDeveloperModeEnabled, !windowBarHostsDeveloperToolbar {
                    BrowserDeveloperToolbar(
                        page: page, browser: browser, pages: pages,
                        permissionCenter: pages.permissionCenter
                    )
                }
            }
        )
        .modifier(
            BrowserTranslationHost(
                translation: page.translation, page: page,
                isActive: isShownPage,
                isLoading: page.live.isLoading,
                isReaderActive: page.readerModeState.isActive
            )
        )
        .onChange(of: page.developerCaptureFeedbackRevision) { _, revision in
            dismissDeveloperFeedback(after: revision)
        }
    }

    /// Shows the tab at the other end of the page's tab sharing, as clicking
    /// it in the sidebar does, when Crest knows it.
    private var sharingCounterpartActivation: (() -> Void)? {
        guard let tabID = pages.tabSharingCounterpart(of: page) else { return nil }
        let browser = browser
        let pages = pages
        return {
            // Select the tab before presenting its page.
            browser.selectTab(tabID)
            pages.select()
        }
    }

    private var focusRestorationGate: BrowserWebFocusRestorationGate {
        BrowserWebFocusRestorationGate(
            browserChromeOwnsFocus:
                browserFocusRestorationGate.browserChromeOwnsFocus
                || focusWindow?.chromeOwnsFocus == true,
            pageChromeOwnsFocus:
                page.isFindPresented
                || page.credentialFillRequest != nil
                || page.credentialSaveCandidate != nil
                || page.autofillSaveCandidate != nil
                || page.isRegionCapturePresented
                || page.shareSourceOffer != nil
                || showsOffScreenShareRequest
                || page.live.failure != nil
                || page.webContentFailureMessage != nil
        )
    }

    /// Whether the page shows what another page of its window, whose tab is
    /// not on screen, asks to share: it is the window's page, in a browser
    /// window rather than a Quick Window.
    private var showsOffScreenShareRequest: Bool {
        !isQuickWindowPage && spaceAccess != nil && pages.commandPage === page
            && pages.offScreenShareRequest != nil
    }

    private var offScreenShareRequest: BrowserOffScreenShareRequest? {
        guard showsOffScreenShareRequest, let spaceAccess else { return nil }
        return BrowserOffScreenShareRequest(pages: pages, spaceAccess: spaceAccess)
    }

    private var pagePresentation: PagePresentation {
        .of(.webPage, page: page)
    }

    /// Whether the page is the one its window shows: a Quick Window's, or the
    /// active tab's in the Space on screen. Its translation follows only then.
    private var isShownPage: Bool {
        if isQuickWindowPage { return true }
        guard pages.activePage === page, let space = browser.shownSpace else { return false }
        return space.id == page.spaceID && space.profileID == page.profileID
    }

    private func dismissDeveloperFeedback(after revision: Int) {
        guard revision > 0 else { return }
        Task { @MainActor in
            try? await Task.sleep(for: Self.developerFeedbackDuration)
            guard page.developerCaptureFeedbackRevision == revision else { return }
            page.dismissDeveloperCaptureFeedback()
        }
    }
}
