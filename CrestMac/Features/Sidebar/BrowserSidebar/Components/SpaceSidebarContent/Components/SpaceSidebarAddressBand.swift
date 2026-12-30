import SwiftUI

/// The address field, wherever the layout stands it. The pager owns the
/// changing extension-strip seam so semantic selection cannot resize the
/// viewport during a Space transition.
///
/// While the pager is on its way to another Space, the field shows that
/// Space's page already: the one the window shows on entering it, which the
/// core publishes before the window enters it and the pager draws as it
/// slides in. The address turns as the slide sets off, as the field's colors
/// do, rather than when it lands.
struct SpaceSidebarAddressBand: View {
    // MARK: - Variables

    /// The Space the window shows.
    let space: SpaceModel
    /// Whether the site controls act for `space`; they offer nothing while it
    /// is being deleted.
    let offersSiteControls: Bool
    /// The tab this window shows in `space`.
    let selectedTabID: UUID?
    let pages: BrowserPagePool
    /// Which Spaces are locked, whose pages the field doesn't show.
    let spaceAccess: BrowserSpaceAccessController
    let capabilities: BrowserInteractionCapabilities
    let address: Binding<String>
    let isAddressEditing: Binding<Bool>
    /// The Space whose address `address` holds. The window brings its field
    /// to a Space's address a moment after it shows the Space, and the field
    /// shows that Space's page until then, as it did while the pager slid to
    /// it.
    var addressSpaceID: () -> UUID? = { nil }
    let addressFocusRequest: Int
    let activateAddress: () -> Void
    let submitAddress: () -> Void
    let commandSurfaceNamespace: Namespace.ID
    let commandPaletteHandoff: BrowserCommandPaletteHandoff
    let siteControlPresentationChanged: (Bool) -> Void
    let siteControlContextMenuPresentationChanged: (Bool) -> Void
    /// How far the field stands in from the band's edges: the sidebar's
    /// layer inset there, none along the top of a page.
    var horizontalInset = BrowserSidebarMetrics.layerInset
    /// The buttons the layout puts in the field, in order, as the core names
    /// them, with the Site Controls a page's prompts ask from where the
    /// field names none.
    var held: [LayoutHeldButton] = []
    /// The layout whose pieces draw the held buttons that aren't the
    /// field's own, or nil where the field holds only its own.
    var heldPieces: BrowserLayoutPieceContext? = nil
    /// The Space the field shows whatever the pager does, as a field that
    /// pages with a swipe draws each Space in view; nil follows the pager's
    /// heading.
    var showing: SpaceModel? = nil

    @Environment(\.browserAddressEdit) private var edit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spacePagerPresentation) private var pagerPresentation
    @Environment(\.browserLayoutHiddenButtons) private var hiddenButtons
    @State private var heading = SpacePagerHeading()
    /// Whether the field is wide enough to keep a button that gives way in a
    /// narrow field. Tracking only the threshold boolean avoids mutating view
    /// state on every animation frame during sidebar-to-top
    /// matched-geometry transitions.
    @State private var hasRoomForCopyURLButton = true
    /// Whether the pointer is over the field, or something opened from it is
    /// in use, which brings out the buttons that show on hover and brings
    /// back one that gave way, in the address's room.
    @State private var isHovering = false
    /// Whether the field's Site Controls are open.
    @State private var showsSiteControls = false

    var body: some View {
        BrowserSidebarAddressField(configuration: addressConfiguration) {
            if let siteControl {
                addressIcon(for: siteControl.page)
            }
        } trailingAccessory: {
            if siteControl != nil, let page = displayedPage, page.credentialHeldSaveCandidate != nil {
                BrowserAddressSavePasswordButton(page: page)
            }
        } heldButton: {
            SpaceSidebarAddressHeldButton(
                held: $0.held, siteControl: siteControl, page: displayedPage, pages: pages, pieces: heldPieces)
        }
        .contentTransition(.opacity)
        .animation(
            SpacePagerSettlement.standardAnimation.unlessReducingMotion(reduceMotion),
            value: isEditing.wrappedValue ? nil : text.wrappedValue
        )
        .onGeometryChange(for: Bool.self) {
            $0.size.width >= BrowserSidebarAddressFieldMetrics.copyURLButtonMinimumWidth
        } action: { hasRoom in
            if hasRoomForCopyURLButton != hasRoom {
                hasRoomForCopyURLButton = hasRoom
            }
        }
        // A button's flyout goes with the button, so what one opens keeps the
        // hover once the pointer moves into it.
        .background {
            BrowserSurfaceHoverTracker(isHeld: showsHeldList) { hovering in
                withAnimation(CrestMotion.controlState.unlessReducingMotion(reduceMotion)) { isHovering = hovering }
            }
            .accessibilityHidden(true)
        }
        .animation(CrestMotion.controlState.unlessReducingMotion(reduceMotion), value: needsSiteControls)
        .padding(.horizontal, horizontalInset)
        .onAppear { heading.connect(pagerPresentation) }
        .onChange(of: pagerPresentation.map(ObjectIdentifier.init)) { _, _ in heading.connect(pagerPresentation) }
        .onDisappear { heading.disconnect() }

    }

    private func addressIcon(for page: BrowserPage) -> some View {
        let editing = edit?.model != nil && edit?.isClosing == false && isSecure
        let result = editing ? edit?.selectedResult : nil
        let size = BrowserSidebarAddressFieldMetrics.securityControlSize
        let swap = AnyTransition.scale(scale: CrestMotion.entranceScale).combined(with: .opacity)
        return ZStack {
            if let result, let model = edit?.model {
                BrowserCommandPaletteActionIcon(
                    model: model, row: result.row, size: 16, isProminent: result.ranked.isProminent
                )
                .accessibilityHidden(true)
                .id(result.id)
                .transition(swap)
            } else if editing, let tab = selectedTab {
                siteIcon(tab)
                    .accessibilityHidden(true)
                    .transition(swap)
            } else {
                BrowserAddressSecurityButton(page: page, isSecure: isSecure)
                    .transition(swap)
            }
        }
        .frame(width: size, height: size)
        .animation(CrestMotion.controlState.unlessReducingMotion(reduceMotion), value: result?.id)
        .animation(edit?.surfaceAnimation(reduceMotion: reduceMotion), value: editing)
    }

    @ViewBuilder
    private func siteIcon(_ tab: TabStateModel) -> some View {
        if pages.peekPage != nil, pages.activeTabID == tab.id {
            let assignment = BrowserTabRuntimeAssignment(
                tabID: tab.id, spaceID: shownSpace.id, profileID: shownSpace.profileID)
            if let peek = pages.tabPeek(matching: assignment), let icon = peek.icon {
                TabFaviconView(subject: BrowserTabFaviconSubject(peek: peek.requestID, peekedIcon: icon), size: 16)
            } else {
                Image(systemName: "globe").foregroundStyle(.secondary)
            }
        } else {
            TabStateFaviconView(
                tab: tab, favicons: pages.browser.core.state.favicons, profileID: shownSpace.profileID, size: 16)
        }
    }

    private var addressConfiguration: BrowserSidebarAddressFieldConfiguration {
        BrowserSidebarAddressFieldConfiguration(
            text: text,
            isEditing: isEditing,
            displayAddress: displayedPage?.live.displayAddress ?? selectedTab?.displayAddress,
            focusRequest: addressFocusRequest,
            isSecure: isSecure,
            progress: 0,
            progressProvider: { [page = displayedPage] in page?.estimatedProgress ?? 0 },
            isLoading: displayedPage?.live.isLoading == true,
            hasResidentPage: displayedPage != nil,
            hasActiveSite: siteControl != nil,
            capabilities: capabilities,
            activate: isArriving ? {} : activateAddress,
            submit: isArriving ? {} : submitAddress,
            morphNamespace: commandSurfaceNamespace,
            spaceID: shownSpace.id,
            spaceHasAddress: selectedTab?.url?.isEmpty == false,
            commandPaletteHandoff: commandPaletteHandoff,
            ownAccent: shownSpace.settings.paint.primary,
            heldButtons: heldButtons
        )
    }

    /// The buttons the field holds, as they show now.
    private var heldButtons: BrowserAddressHeldButtons {
        func placed(_ held: LayoutHeldButton) -> BrowserAddressHeldButtons.Button? {
            guard shows(held) else { return nil }
            return BrowserAddressHeldButtons.Button(held: held, showsOnHover: held.showsOnHover, isOut: isOut(held))
        }
        return BrowserAddressHeldButtons(
            leading: held.filter(\.leads).compactMap(placed),
            trailing: held.filter { !$0.leads }.compactMap(placed))
    }

    /// Whether the field shows `held` now: one that shows with the site only
    /// while the field shows a live site and isn't being edited, one that
    /// gives way in a narrow field only where it has room or the pointer is
    /// over it, and every other where the layout's pieces draw it. One set to
    /// hide while it can't run doesn't show while its run leaves it out.
    private func shows(_ held: LayoutHeldButton) -> Bool {
        guard !held.hides || hiddenButtons?.ids.contains(held.id) != true else { return false }
        guard let button = held.command.button, button.showsWithSite else { return heldPieces != nil }
        guard !isEditing.wrappedValue, siteControl != nil else { return false }
        return !button.givesWayWhenNarrow || held.showsOnHover || isHovering || hasRoomForCopyURLButton
    }

    /// Whether `held`, where it shows on hover, is out now: while the pointer
    /// is over the field and the field isn't being edited, and the Site
    /// Controls while something needs them.
    private func isOut(_ held: LayoutHeldButton) -> Bool {
        !isEditing.wrappedValue && (isHovering || (held.command.button?.view.asksForSite == true && needsSiteControls))
    }

    /// Whether the Site Controls have something to show wherever the pointer
    /// is: a site's request, a page of theirs a command asked for, or
    /// themselves while they are open.
    private var needsSiteControls: Bool {
        guard let page = siteControl?.page else { return false }
        return showsSiteControls || page.sitePermissionRequests.current != nil
            || heldPieces?.model.chrome.asksForSiteControls(of: page) == true
    }

    /// Whether a list one of the field's buttons opened is out over the page.
    private var showsHeldList: Bool {
        guard let heldPieces else { return false }
        return held.contains(where: heldPieces.showsList)
    }

    /// The Space the field shows: the one the pager is on its way to while
    /// it moves, else the one the window shows.
    private var shownSpace: SpaceModel {
        if let showing { return showing }
        return heading.spaceID.flatMap { id in pages.browser.availableSpaces.first { $0.id == id } } ?? space
    }

    /// Whether the field shows a Space the window doesn't show yet. A click
    /// on it does nothing until the window shows the Space.
    private var isArriving: Bool { shownSpace.id != space.id }

    /// Whether the window's field doesn't hold the address of `space` yet,
    /// which it takes a moment after the window shows the Space.
    private var awaitsAddress: Bool {
        addressSpaceID().map { $0 != space.id } ?? false
    }

    /// Whether the field shows the page the window shows on entering the
    /// Space it shows, rather than what the window's field holds.
    private var showsEntry: Bool {
        isArriving || (awaitsAddress && !isAddressEditing.wrappedValue)
    }

    /// The tab the field shows: the one the window shows in `space`, or, in
    /// a Space the pager is on its way to, the one the window shows on
    /// entering it. Entering opens a Start Page in place of an unloaded page,
    /// as the page the pager draws there does, and the field shows none, as
    /// it does for a locked Space.
    private var shownTabID: UUID? {
        guard showsEntry else { return selectedTabID }
        let space = shownSpace
        guard !spaceAccess.isLocked(space), !pages.requiresStartPageOnEntry(to: space) else { return nil }
        return pages.browser.focusedCard(in: space)?.id
    }

    /// The field's text: what the window's field holds, or the address of
    /// the tab of a Space the pager is on its way to or the window has just
    /// shown.
    private var text: Binding<String> {
        showsEntry ? .constant(selectedTab?.url ?? "") : address
    }

    private var isEditing: Binding<Bool> {
        isArriving ? .constant(false) : isAddressEditing
    }

    private var selectedTab: TabStateModel? {
        shownTabID.flatMap { shownSpace.shownTab($0) }
    }

    /// The page the field shows: the Peek open over the tab it shows, or else
    /// the tab's own page, as the page commands act on.
    private var displayedPage: BrowserPage? {
        guard let tabPage else { return nil }
        guard pages.activeTabID == shownTabID else { return tabPage }
        return pages.peekPage ?? tabPage
    }

    /// The page the field's Site Controls stand for: while the field shows
    /// the window's tab, the page a site's request waits on, the Peek or the
    /// tab beneath it, so its prompt shows from the field; or else the page
    /// the field shows.
    private var siteControlPage: BrowserPage? {
        guard tabPage != nil, pages.activeTabID == shownTabID else { return displayedPage }
        return pages.promptPage ?? displayedPage
    }

    private var tabPage: BrowserPage? {
        guard let shownTabID else { return nil }
        let space = shownSpace
        let assignment = BrowserTabRuntimeAssignment(
            tabID: shownTabID, spaceID: space.id, profileID: space.profileID
        )
        // The tab's page stands in until the window makes it the active
        // one: through a slide to its Space, and in the moment the window
        // takes it on, so the field's controls neither leave nor return.
        guard let page = pages.activePage(matching: assignment) else {
            return spaceAccess.isLocked(space) ? nil : pages.residentPage(matching: assignment)
        }
        return page
    }

    private var isSecure: Bool {
        PageSecurity.isSecure(page: displayedPage?.live, storedAddress: selectedTab?.url)
    }

    private var siteControl: BrowserSiteControlConfiguration? {
        guard offersSiteControlsForShownSpace, let page = siteControlPage, page.live.displayURL != nil else {
            return nil
        }
        return BrowserSiteControlConfiguration(
            page: page,
            space: shownSpace,
            selectedTabID: shownTabID,
            presentationChanged: {
                showsSiteControls = $0
                siteControlPresentationChanged($0)
            },
            contextMenuPresentationChanged:
                siteControlContextMenuPresentationChanged
        )
    }

    /// Whether the site controls act for the Space the field shows: as the
    /// window says for `space`, and, for a Space the pager is on its way to,
    /// while the window shows its page alone and isn't deleting it.
    private var offersSiteControlsForShownSpace: Bool {
        guard isArriving else { return offersSiteControls }
        return !pages.browser.isDeleting(shownSpace.id) && pages.browser.cards(in: shownSpace).count < 2
    }
}
