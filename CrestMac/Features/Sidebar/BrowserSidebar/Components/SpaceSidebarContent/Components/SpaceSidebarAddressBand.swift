import SwiftUI

/// Fixed address controls. The pager owns the changing extension-strip seam
/// so semantic selection cannot resize the viewport during a Space transition.
/// The same field stands along the top of a lone page while the address bar
/// is on top (``BrowserWindowAddressBar``).
///
/// While the pager is on its way to another Space, the field shows that
/// Space's page already: the one the window shows on entering it, which the
/// core publishes before the window enters it and the pager draws as it
/// slides in. The address turns as the slide sets off, as the field's colors
/// do, rather than when it lands.
struct SpaceSidebarAddressBand: View {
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.spacePagerPresentation) private var pagerPresentation
    @State private var heading = SpacePagerHeading()
    /// Whether the field is wide enough to show Copy URL beside Site Controls.
    /// Tracking only the threshold boolean avoids mutating view state on every
    /// animation frame during sidebar-to-top matched-geometry transitions.
    @State private var hasRoomForCopyURLButton = true
    /// Whether the pointer is over the field, which brings Copy URL back in a
    /// field too narrow to keep it, in the address's room.
    @State private var isHovering = false

    var body: some View {
        BrowserSidebarAddressField(configuration: addressConfiguration) {
            if let siteControl {
                BrowserAddressSecurityButton(
                    page: siteControl.page,
                    isSecure: isSecure
                )
            }
        } trailingAccessory: {
            if let siteControl {
                if let page = displayedPage, page.credentialHeldSaveCandidate != nil {
                    BrowserAddressSavePasswordButton(page: page)
                }
                if let copyURLPage {
                    BrowserAddressCopyURLButton(page: copyURLPage)
                }
                BrowserSiteControlButton(configuration: siteControl)
            }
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
        .onHover { hovering in
            withAnimation(CrestMotion.controlState.unlessReducingMotion(reduceMotion)) { isHovering = hovering }
        }
        .padding(.horizontal, horizontalInset)
        .onAppear { heading.connect(pagerPresentation) }
        .onChange(of: pagerPresentation.map(ObjectIdentifier.init)) { _, _ in heading.connect(pagerPresentation) }
        .onDisappear { heading.disconnect() }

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
            branding: shownSpace.settings.look
        )
    }

    /// The Space the field shows: the one the pager is on its way to while
    /// it moves, else the one the window shows.
    private var shownSpace: SpaceModel {
        heading.spaceID.flatMap { id in pages.browser.availableSpaces.first { $0.id == id } } ?? space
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

    /// The page the Copy URL button copies, while the person turned the
    /// button on, the field has room for it or the pointer is over it, and
    /// the page has an address to copy.
    private var copyURLPage: BrowserPage? {
        guard BrowserDeviceAppearanceStore.shared.address.showsCopyURLButton,
            isHovering || hasRoomForCopyURLButton,
            let page = displayedPage, page.live.documentURL != nil
        else { return nil }
        return page
    }

    private var siteControl: BrowserSiteControlConfiguration? {
        guard offersSiteControlsForShownSpace, let page = displayedPage, page.live.displayURL != nil else {
            return nil
        }
        return BrowserSiteControlConfiguration(
            page: page,
            space: shownSpace,
            selectedTabID: shownTabID,
            presentationChanged: siteControlPresentationChanged,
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
