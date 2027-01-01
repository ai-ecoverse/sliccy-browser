import SwiftUI

struct BrowserWebPageSurface: View {
    let page: BrowserPage
    let browser: BrowserStore
    let pagePresentation: PagePresentation
    /// Whether the window's page commands act on this page: a Peek open over
    /// the active tab, or else the tab's own page. That page alone takes the
    /// keyboard, for its find bar and as focus returns to it, so the tab
    /// under an open Peek never takes it from the Peek.
    let isPageActive: Bool
    let focusRestorationGate: BrowserWebFocusRestorationGate
    /// Where the tab holding a page sits in its Space and what it is called,
    /// for lists that follow the sidebar.
    var tabPlacement: (UUID) -> BrowserShareSourceOffer.TabPlacement? = { _ in nil }
    /// Whether the page may offer the page of an id to share: one whose tab
    /// the page's own Space shows.
    var offersPage: (UUID) -> Bool = { _ in true }
    /// Shows the tab at the other end of the page's tab sharing, when Crest
    /// knows it; the sharing bars lead there.
    var goToSharingCounterpart: (() -> Void)? = nil
    /// What another page of the window, whose tab is not on screen, asks to
    /// share, shown over this page while it is the window's page.
    var offScreenShareRequest: BrowserOffScreenShareRequest? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.browserMacWindows) private var windows
    @Environment(\.browserPagePresentationWindowID) private var windowID
    @Environment(\.pagesAskForThemselves) private var asksForItself
    /// How far down the page's top trailing corner a site's request reaches,
    /// which an offer to save stands below.
    @State private var requestDepth: CGFloat = 0

    /// The agent using the page's tab now, when one does.
    private var agent: AgentSessionState? {
        guard let tabID = browser.core.state.pages[page.corePage.id]?.tabID else { return nil }
        return browser.core.state.agentSessions.first { $0.tabIDs.contains(tabID) }
    }

    /// Whether the page shows rather than its loading screen: once it has
    /// committed a document and painted, so a page opening in dark mode never
    /// shows the engine's white background in between. A warning about a page
    /// shows before the page does.
    private var revealsWebContent: Bool {
        page.committedNavigationCount > 0 && page.hasPaintedContent || page.showsFraudWarning
    }

    var body: some View {
        ZStack(alignment: .top) {
            BrowserPlatformWebView(
                page: page,
                isPageActive: isPageActive,
                focusRestorationGate: focusRestorationGate
            )
            .onGeometryChange(for: CGRect.self) { geometry in
                geometry.frame(in: .global)
            } action: { _ in
                (page.nativeView as? any BrowserNativePageSurfaceLifecycle)?.presentationGeometryDidChange()
            }
            .accessibilityLabel(page.live.title.isEmpty ? "Web page" : page.live.title)
            .opacity(revealsWebContent ? 1 : 0)
            // Make the painted page available in the same update that
            // retires the cover. Only the cover animates the reveal.
            .animation(nil, value: revealsWebContent)

            BrowserPageLoadingPresentation(page: page, revealsWebContent: revealsWebContent)

            if let hover = page.linkHover { BrowserLinkHoverPreview(hover: hover) }

            if page.isFindPresented {
                BrowserFindBar(
                    port: findPort,
                    capabilities: capabilities,
                    isPageActive: isPageActive
                )
                .padding(BrowserWebPageSurfaceMetrics.overlayPadding)
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity,
                    alignment: .topTrailing
                )
            }

            if !page.visibleEngineInfoBars.isEmpty {
                BrowserEngineInfoBarStack(page: page, goToSharingCounterpart: goToSharingCounterpart)
            }

            if let agent, let pointer = page.agentPointer {
                BrowserAgentPointerOverlay(pointer: pointer, session: agent, zoom: page.renderedPageZoom)
                    .zIndex(BrowserWebPageSurfaceMetrics.agentPointerZIndex)
            }

            // The bars along the page's foot stack, the picker's above an
            // agent's.
            VStack(spacing: BrowserWebPageSurfaceMetrics.overlayPadding) {
                if page.elementPicker.isActive {
                    BrowserElementPickerBar(picker: page.elementPicker)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if let agent {
                    BrowserAgentPageBar(session: agent) {
                        if let tabID = browser.core.state.pages[page.corePage.id]?.tabID {
                            _ = try? browser.core.send(StopAgentTab(tabID: tabID))
                        }
                    }
                    .transition(.opacity)
                }
            }
            .padding(BrowserWebPageSurfaceMetrics.overlayPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

            BrowserWebPageFailureOverlay(page: page, pagePresentation: pagePresentation)

            BrowserCredentialChrome(
                presentation: BrowserCredentialChromePresentation.resolve(
                    saveCandidate: page.credentialSaveCandidate,
                    fillRequest: page.credentialFillRequest,
                    autofillSaveCandidate: page.autofillSaveCandidate
                ),
                fillPort: credentialFillPort,
                savePort: credentialSavePort,
                browser: browser,
                capabilities: capabilities,
                cornerDepth: requestDepth
            )

            if asksForItself {
                BrowserPageSiteRequests(page: page, browser: browser, isPageActive: isPageActive) { requestDepth = $0 }
            }

            if page.isInFullscreenWindow {
                BrowserFullscreenWindowPermission(page: page)
                    .pagePermissionHost(page.sitePermissionRequests)
            }

            if page.isRegionCapturePresented {
                BrowserRegionCaptureOverlay(page: page)
                    .zIndex(BrowserWebPageSurfaceMetrics.regionCaptureZIndex)
            }

            if let offer = page.shareSourceOffer {
                BrowserShareSourcePicker(
                    offer: offer.keeping(offersPage), requestingPageID: page.corePage.id, tabPlacement: tabPlacement,
                    requestingTabName: tabPlacement(page.corePage.id)?.name ?? page.live.title
                ) { choice in
                    page.answer(offer, with: choice)
                }
                .id(offer.id)
                .zIndex(BrowserWebPageSurfaceMetrics.sharePickerZIndex)
            } else if let offScreenShareRequest {
                offScreenShareRequest
                    .zIndex(BrowserWebPageSurfaceMetrics.sharePickerZIndex)
            }
        }
        .animation(reduceMotion ? nil : CrestMotion.step, value: page.elementPicker.isActive)
        .onChange(of: page.live.documentURL) {
            // The engine's own passwords and autofill pages belong to Crest's
            // Settings › Autofill, which opens instead; the page steps away.
            guard page.showsEngineAutofillPage, let openPasswordSettings else { return }
            let leaving = page.leaveEngineAutofillPage { [browser, page] in
                guard let tabID = page.navigationContext?.tabID else { return }
                browser.closeTab(tabID, in: page.spaceID)
            }
            if leaving { openPasswordSettings() }
        }
    }

    /// The questions the find bar asks, bound to this surface's page.
    private var findPort: BrowserFindPort {
        var port = BrowserFindPort(page: page)
        port.matches = { page.findMatches }
        port.focusesQueryField = { page.findFocusesQueryField }
        return port
    }

    /// What a credential fill prompt asks of this surface's page.
    ///
    /// The zoom is carried because this shell anchors the prompt under the
    /// field that raised it, and the page reports that field in its own CSS
    /// pixels. The chrome is a sibling of the web view inside one box, so the
    /// zoom is the only thing between the two.
    private var credentialFillPort: BrowserCredentialFillPort {
        BrowserCredentialFillPort(
            page: page, contentScale: page.renderedPageZoom, openPasswords: openPasswordSettings)
    }

    /// Opens Settings at the passwords of the page's Space, in this window.
    private var openPasswordSettings: (() -> Void)? {
        guard let windows, let windowID, let space = browser.spaceModel(page.spaceID) else { return nil }
        let assignment = BrowserSpaceRuntimeAssignment(space: space)
        return { windows.openSettings(.passwords, for: assignment, in: windowID) }
    }

    /// What the save prompt asks of this surface's page. This shell makes no
    /// offer to the system's Passwords app, so it binds none.
    private var credentialSavePort: BrowserCredentialSavePort {
        BrowserCredentialSavePort(page: page, offerToSystemPasswords: nil)
    }

    /// What this shell can do: a pointer rests over the chrome and nothing is
    /// aimed at with a finger.
    private var capabilities: BrowserInteractionCapabilities {
        BrowserInteractionCapabilities()
    }
}
