import AppKit
import SwiftUI

/// The Site Controls button beside a page's address, and the popover of the
/// page's Site Controls it opens. A permission request the page makes opens
/// it on its own, waiting under the actions; a command such as Show QR Code
/// opens it on one of its pages.
struct BrowserSiteControlButton: View {
    // MARK: - Types

    /// Whether the control is on screen, held by reference so a check made
    /// after its popover closes reads the control as it is then.
    @MainActor
    private final class Presence {
        var isOnScreen = false
    }

    // MARK: - Variables

    let configuration: BrowserSiteControlConfiguration
    var size = BrowserSiteControlMetrics.triggerSize
    /// How far past the button its presses reach.
    var pressReach = EdgeInsets()

    @State private var isPresented = false
    @State private var presence = Presence()
    /// The open Site Controls, made when the popover opens and dropped when
    /// it closes, so each opening starts at the root.
    @State private var model: SiteControlsModel?
    /// Where the button stands in the layout, which the popover opens from
    /// toward the window's free room.
    @State private var opening = BrowserLayoutAnchor()
    @Environment(\.browserSiteControlAnchor) private var anchor
    @Environment(\.browserWindowCommands) private var commands

    /// Whether the page's requests ask from this control: not while the page
    /// is in full screen in a window of its own, where it asks for itself.
    private var presentsRequests: Bool {
        configuration.presentsRequests && !configuration.page.isInFullscreenWindow
    }
    /// Whether the control may open for those requests now. A window leaving
    /// full screen would close it again, which isn't the person's answer.
    private var opensForRequests: Bool {
        presentsRequests && commands?.actions.chrome.isLeavingFullScreen != true
    }

    var body: some View {
        BrowserSiteControlTrigger(
            isPresented: presentationBinding,
            blockedPopupNotice: configuration.page.blockedPopupNotice,
            waitsOnPermission: configuration.page.sitePermissionRequests.current != nil,
            size: size,
            pressReach: pressReach
        )
        .crestPopover(isPresented: presentationBinding, arrowEdge: opening.edge == nil ? .top : opening.openingEdge) {
            if let model {
                SiteControlsView(model: model) {
                    BrowserEngineSiteControlsTiles(
                        page: configuration.page, space: configuration.space, url: configuration.page.live.documentURL,
                        dismiss: { dismiss() })
                } extensionsPage: {
                    BrowserEngineSiteControlsExtensionsPage(
                        page: configuration.page, space: configuration.space, url: configuration.page.live.documentURL,
                        dismiss: { dismiss() })
                }
                .environment(\.siteControlsMetrics, .popover)
                .environment(\.siteControlsMaxHeight, popoverMaxHeight)
                .accessibilityIdentifier("browser-site-controls-popover")
            }
        }
        .environment(\.crestPopoverAwaitsAnswer, configuration.page.sitePermissionRequests.current != nil)
        // This control opens the window's extension list, so it is where an
        // extension popup goes when the keyboard asked for one and the
        // extension has no pinned tile to anchor to.
        .background {
            if let anchor { BrowserSiteControlAnchorHost(anchor: anchor) }
        }
        .background { BrowserLayoutAnchorHost(anchor: opening) }
        .pagePermissionHost(presentsRequests ? configuration.page.sitePermissionRequests : nil)
        .onChange(of: configuration.page.sitePermissionRequests.current?.id) {
            guard opensForRequests else { return }
            // A request opens Site Controls on its own, at the root where it
            // waits, and asks to be remembered as any new request does; once
            // it is answered, they close again unless the person opened them.
            model?.remembersPermission = true
            if configuration.page.sitePermissionRequests.current != nil {
                openForRequest()
                model?.showRoot()
            } else if !isPresented {
                model = nil
            }
            configuration.presentationChanged(presentationBinding.wrappedValue)
        }
        .onChange(of: opensForRequests) { _, opens in
            // The page went to full screen with a request waiting, which goes
            // with it, or came back with one.
            if opens {
                openForWaitingRequest()
            } else if !isPresented {
                model = nil
                configuration.presentationChanged(false)
            }
        }
        .onChange(of: commands?.actions.chrome.siteControlsRequest) { takeRequest() }
        .onAppear {
            presence.isOnScreen = true
            openForWaitingRequest()
            takeRequest()
        }
        .onDisappear {
            presence.isOnScreen = false
            if isPresented {
                presentationBinding.wrappedValue = false
            } else if presentationBinding.wrappedValue {
                // Open only for a waiting request, which stays for the page's
                // next control.
                configuration.presentationChanged(false)
            }
        }
        .onChange(of: BrowserSpaceRuntimeAssignment(space: configuration.space)) {
            // The stationary address field survives a Space change; its old
            // site's popover must still end at that assignment boundary.
            guard isPresented else { return }
            presentationBinding.wrappedValue = false
        }
    }

    // MARK: - Actions - Presentation

    /// The tallest the popover can be on the screen showing the window, so
    /// all of it fits there and its root scrolls to the rest.
    private var popoverMaxHeight: CGFloat {
        guard let screen = NSScreen.main else { return .infinity }
        return max(screen.visibleFrame.height - BrowserSiteControlMetrics.popoverScreenAllowance, 0)
    }

    /// Opens Site Controls where a command asked, when it asked for this
    /// control's page.
    private func takeRequest() {
        guard let chrome = commands?.actions.chrome,
            let request = chrome.takeSiteControlsRequest(for: configuration.page)
        else { return }
        if let model {
            if let destination = request.destination { model.open(destination) } else { model.showRoot() }
        } else {
            prepare(opening: request.destination)
        }
        presentationBinding.wrappedValue = true
    }

    /// Opens the control for a request that waited while the control was away
    /// or the page asked for itself, which keeps what shows the control out.
    private func openForWaitingRequest() {
        guard opensForRequests, configuration.page.sitePermissionRequests.current != nil else { return }
        openForRequest()
        configuration.presentationChanged(presentationBinding.wrappedValue)
    }

    /// Opens Site Controls for a waiting request, focusing a split card first
    /// so the commands they run act on the card that asked.
    private func openForRequest() {
        focusCard()
        prepare(opening: nil)
    }

    /// Makes the Site Controls the popover shows, on `destination` or the
    /// root, unless they are open already.
    private func prepare(opening destination: SiteControlsPage?) {
        guard model == nil, let commands else { return }
        let controls = BrowserMacSiteControls(
            configuration: configuration, actions: commands.actions
        ) { [binding = presentationBinding] in binding.wrappedValue = false }
        model = SiteControlsModel(platform: controls, page: destination)
    }

    /// Puts Site Controls away, as an extension that leads elsewhere does.
    private func dismiss() {
        presentationBinding.wrappedValue = false
    }

    /// The person closed the popover over a waiting request, which dismisses
    /// it. A window closing, or its page moving to another window, closes the
    /// popover too, and takes the control off screen in the same turn: that
    /// leaves the request for the page's next window.
    private func dismissPermissionRequests() {
        let (controller, presence) = (configuration.page.sitePermissionRequests, presence)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard presence.isOnScreen else { return }
                controller.cancelAll()
            }
        }
    }

    /// A split card's Site Controls act for its tab, so opening them focuses
    /// the card, which the tab and page commands follow.
    private func focusCard() {
        guard let tabID = configuration.selectedTabID, let actions = commands?.actions,
            actions.browser.shownTab?.id != tabID,
            actions.presentedSplitMembers.contains(where: { $0.id == tabID })
        else { return }
        actions.browser.selectTab(tabID)
        actions.pages.select()
    }

    private var presentationBinding: Binding<Bool> {
        Binding {
            (isPresented || (opensForRequests && configuration.page.sitePermissionRequests.current != nil))
                && model != nil
        } set: { isPresented in
            if !isPresented, opensForRequests,
                configuration.page.sitePermissionRequests.current != nil
            {
                dismissPermissionRequests()
            }
            if isPresented {
                focusCard()
                prepare(opening: nil)
            }
            guard isPresented != self.isPresented else {
                if !isPresented { model = nil }
                return
            }
            self.isPresented = isPresented
            if !isPresented { model = nil }
            configuration.presentationChanged(isPresented)
        }
    }
}

extension View {
    /// Hosts the requests of the window's pages that may ask, its tab and the
    /// Peek over it, beside a control that shows one of theirs: a request
    /// waits its turn while the other's popover is open, rather than ending
    /// for want of a place to ask.
    func waitingPromptHosts(of pages: BrowserPagePool) -> some View {
        pagePermissionHost(pages.activePage?.sitePermissionRequests)
            .pagePermissionHost(pages.peekPage?.sitePermissionRequests)
    }
}
