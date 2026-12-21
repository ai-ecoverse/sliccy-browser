import SwiftUI

/// The address field in a page card's bar: the card's own page, its lock,
/// address, Copy URL, reload and Site Controls, dressed as the sidebar's field
/// is. The regular field opens the window's command palette to edit its
/// address. A developer page keeps its full-URL field in its own toolbar,
/// where it has the card's full width even in a narrow split.
struct BrowserPageCardAddressField: View {
    // MARK: - Static Variables

    /// The sidebar's own field, so the two match in height, corners and
    /// spacing, and follow the same corner setting.
    private static let metrics = BrowserSidebarAddressFieldMetrics.pointer

    // MARK: - Variables

    let page: BrowserPage?
    let tab: TabStateModel?
    let space: SpaceModel?
    let pages: BrowserPagePool
    /// Whether the window's palette lies over this field, which then hides
    /// under it until the palette closes.
    let isUnderPalette: Bool
    /// Where the field reports its frame for the palette to drop out of.
    let fieldFrames: BrowserPageBarFieldFrames
    let activate: () -> Void

    /// Whether the field is wide enough to show Copy URL beside Site Controls.
    @State private var hasRoomForCopyURLButton = true
    /// Whether the pointer is over the field, which brings Copy URL back in a
    /// field too narrow to keep it.
    @State private var isHovering = false
    /// This field's stamp on the frame it reports, so a field for the same
    /// tab arriving before this one leaves keeps its entry.
    @State private var frameOwner = UUID()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showsDeveloperToolbar: Bool {
        guard let tab, !pages.isMirroringPage(for: tab.id) else { return false }
        return page?.isDeveloperModeEnabled == true
    }

    var body: some View {
        controls
            .browserAddressFieldSurface(
                metrics: Self.metrics,
                progress: 0,
                progressProvider: { [page] in page?.estimatedProgress ?? 0 },
                isLoading: page?.live.isLoading == true,
                isEditing: false,
                branding: space?.settings.look,
                activate: showsDeveloperToolbar ? nil : activate
            )
            // Fades as the palette's surface grows out of it, and back as the
            // palette shrinks into it, at the sidebar field's pace.
            .animation(
                isUnderPalette ? BrowserCommandSurfaceMorph.leadingFade : BrowserCommandSurfaceMorph.trailingFade
            ) {
                $0.opacity(isUnderPalette ? 0 : 1)
            }
            .allowsHitTesting(!isUnderPalette)
            .onGeometryChange(for: Bool.self) {
                $0.size.width >= BrowserSidebarAddressFieldMetrics.copyURLButtonMinimumWidth
            } action: { hasRoom in
                if hasRoomForCopyURLButton != hasRoom {
                    hasRoomForCopyURLButton = hasRoom
                }
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { frame in
                if let tabID = tab?.id { fieldFrames.register(frame, for: tabID, owner: frameOwner) }
            }
            .onDisappear {
                if let tabID = tab?.id { fieldFrames.removeFrame(for: tabID, owner: frameOwner) }
            }
            .onHover { hovering in
                withAnimation(CrestMotion.controlState.unlessReducingMotion(reduceMotion)) { isHovering = hovering }
            }
    }

    // MARK: - Actions - Drawing

    private var controls: some View {
        HStack(spacing: Self.metrics.contentSpacing) {
            leadingControl
            if showsDeveloperToolbar {
                Spacer(minLength: 0)
            } else {
                BrowserAddressContent(
                    text: .constant(address),
                    isEditing: .constant(false),
                    displayAddress: page?.live.displayAddress ?? tab?.displayAddress,
                    activate: activate,
                    editorAccessibilityLabel: "Page address",
                    editorAccessibilityIdentifier: "page-card-address",
                    summaryAccessibilityIdentifier: "page-card-address-display",
                    display: BrowserDeviceAppearanceStore.shared.address.display,
                    submit: {}
                )
            }
            HStack(spacing: Self.metrics.accessorySpacing) {
                if let page, page.credentialHeldSaveCandidate != nil {
                    BrowserAddressSavePasswordButton(page: page)
                }
                if let copyURLPage {
                    BrowserAddressCopyURLButton(page: copyURLPage)
                }
                if let page {
                    BrowserReloadControl(
                        isLoading: page.live.isLoading,
                        isDeveloperMode: page.isDeveloperModeEnabled,
                        reloadOrStop: { page.performReload(.standard) },
                        reload: { page.performReload(.standard) },
                        reloadFromOrigin: { page.performReload(.fromOrigin) },
                        clearCookiesAndReload: { await page.clearSiteData(.siteData) },
                        reloadControlSize: BrowserPageBarMetrics.reloadControlSize,
                        menuControlSize: BrowserPageBarMetrics.reloadMenuControlSize
                    )
                }
                if let siteControl {
                    BrowserSiteControlButton(configuration: siteControl)
                }
            }
        }
    }

    /// The certificate button for a live site, else the lock or the search
    /// glyph in its place.
    @ViewBuilder
    private var leadingControl: some View {
        if let page, page.live.displayURL != nil {
            BrowserAddressSecurityButton(page: page, isSecure: isSecure)
        } else {
            BrowserSidebarAddressPlaceholderGlyph(isSecure: isSecure, metrics: Self.metrics)
        }
    }

    /// The page's address, or the tab's while it has no page.
    private var address: String {
        page?.live.displayURL?.absoluteString ?? tab?.url ?? ""
    }

    private var isSecure: Bool {
        PageSecurity.isSecure(page: page?.live, storedAddress: tab?.url)
    }

    /// The page the Copy URL button copies, while the person turned the
    /// button on, the field has room for it or the pointer is over it, and
    /// the page has an address to copy.
    private var copyURLPage: BrowserPage? {
        guard BrowserDeviceAppearanceStore.shared.address.showsCopyURLButton,
            isHovering || hasRoomForCopyURLButton,
            let page, page.live.documentURL != nil
        else { return nil }
        return page
    }

    /// The page's Site Controls: its site settings, permission requests and
    /// extensions. A request on this card's page opens them here, on this
    /// card, whether or not it has focus.
    private var siteControl: BrowserSiteControlConfiguration? {
        guard let page, page.live.displayURL != nil, let space else { return nil }
        return BrowserSiteControlConfiguration(
            page: page, space: space, selectedTabID: tab?.id,
            presentationChanged: { _ in }, contextMenuPresentationChanged: { _ in })
    }
}
