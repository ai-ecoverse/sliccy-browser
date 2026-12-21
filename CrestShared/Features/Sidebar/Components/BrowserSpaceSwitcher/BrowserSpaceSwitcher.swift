import SwiftUI

/// The one control both shells move between Spaces with.
///
/// The two shells reached the switcher differently enough that they kept two
/// of them, but the difference was never styling — it was arrangement, and
/// arrangement follows from what the shell's reader can aim at. So there is
/// one switcher whose layout the shell's `BrowserInteractionCapabilities`
/// choose, and two shared arrangements underneath
/// it. Accessories, and the controls the shell puts in the strip's corners,
/// are inputs the scrolling arrangement simply ignores.
struct BrowserSpaceSwitcher<OuterCorner: View, InnerCorner: View>: View {
    // MARK: - Variables

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let appearance = BrowserDeviceAppearanceStore.shared

    let browser: BrowserStore

    /// Held directly rather than behind the sidebar's page seam, the way
    /// `BrowserSidebarUtilityCoordinator` holds it: the switcher issues no page
    /// commands, it only needs to know what the profile has downloaded.
    let downloadCenter: BrowserDownloadCenter
    let capabilities: BrowserInteractionCapabilities
    let selectSpace: (UUID) -> Void
    var accessories = BrowserSpaceSwitcherAccessories()
    /// The control the strip holds in its outer corner, at the window's edge,
    /// such as the Mac's Library button, or nil for none.
    var outerCorner: OuterCorner?
    /// The control the strip holds in the corner across from it, at the page's
    /// edge, such as the Mac's Space manager button, or nil for none.
    var innerCorner: InnerCorner?

    // MARK: - Initializers

    init(
        browser: BrowserStore, downloadCenter: BrowserDownloadCenter, capabilities: BrowserInteractionCapabilities,
        selectSpace: @escaping (UUID) -> Void, accessories: BrowserSpaceSwitcherAccessories = .init(),
        outerCorner: OuterCorner?, innerCorner: InnerCorner?
    ) {
        self.browser = browser
        self.downloadCenter = downloadCenter
        self.capabilities = capabilities
        self.selectSpace = selectSpace
        self.accessories = accessories
        self.outerCorner = outerCorner
        self.innerCorner = innerCorner
    }

    // MARK: - Actions - Drawing

    var body: some View {
        arrangement
            // Icons and dots cross-fade, and the switcher eases to its new width.
            .animation(CrestMotion.styleChange.unlessReducingMotion(reduceMotion), value: appearance.spaceIcons)
    }

    @ViewBuilder private var arrangement: some View {
        switch capabilities.spaceSwitcherArrangement {
        case .compactStrip:
            BrowserSpaceSwitcherCompactStrip(
                spaces: spaces,
                selectedSpaceID: selectedSpaceID,
                reorderState: sidebarInteraction.sidebarReorderState,
                metrics: metrics,
                iconSizing: appearance.spaceIconSizing,
                chosenIconScale: appearance.spaceIconScale,
                selectSpace: selectSpace,
                accessories: accessories,
                outerCorner: outerCorner,
                innerCorner: innerCorner,
                downloads: downloads
            )
        case .scrollingSegments:
            BrowserSpaceSwitcherScrollingSegments(
                spaces: spaces,
                selectedSpaceID: selectedSpaceID,
                reorderState: sidebarInteraction.sidebarReorderState,
                metrics: metrics,
                iconSizing: appearance.spaceIconSizing,
                chosenIconScale: appearance.spaceIconScale,
                selectSpace: selectSpace
            )
        }
    }

    /// Read only where an accessory is there to wear the badge, so a shell
    /// without one never touches the download center from here.
    private var downloads: BrowserSpaceSwitcherDownloads {
        guard accessories.commonLists != nil,
            let space = browser.shownSpace
        else { return .none }
        return BrowserSpaceSwitcherDownloads(
            items: downloadCenter.items(for: space.profileID),
            newItems: downloadCenter.unacknowledgedItems(for: space.profileID),
            badgeColor: space.settings.look.primaryColor.color
        )
    }

    private var spaces: [BrowserSpaceIdentity] {
        browser.availableSpaces.map(BrowserSpaceIdentity.init(space:))
    }

    private var selectedSpaceID: UUID {
        browser.selectedSpaceID
    }

    private var metrics: BrowserSpacePickerMetrics {
        capabilities.spacePickerMetrics
    }
}

extension BrowserSpaceSwitcher where OuterCorner == Never, InnerCorner == Never {
    /// A switcher with nothing in its corners.
    init(
        browser: BrowserStore, downloadCenter: BrowserDownloadCenter, capabilities: BrowserInteractionCapabilities,
        selectSpace: @escaping (UUID) -> Void, accessories: BrowserSpaceSwitcherAccessories = .init()
    ) {
        self.init(
            browser: browser, downloadCenter: downloadCenter, capabilities: capabilities, selectSpace: selectSpace,
            accessories: accessories, outerCorner: nil, innerCorner: nil)
    }
}
