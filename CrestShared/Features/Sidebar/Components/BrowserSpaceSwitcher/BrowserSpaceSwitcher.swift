import SwiftUI

/// The Space switcher at the foot of a touch shell's sidebar: every Space in
/// a track that scrolls, centring the selected one. The Mac's sidebar is laid
/// out by its layout, whose Space Switcher piece draws its own.
struct BrowserSpaceSwitcher: View {
    // MARK: - Variables

    @Environment(BrowserSidebarInteractionState.self) private var sidebarInteraction
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let appearance = BrowserDeviceAppearanceStore.shared

    let browser: BrowserStore
    let capabilities: BrowserInteractionCapabilities
    let selectSpace: (UUID) -> Void

    // MARK: - Actions - Drawing

    var body: some View {
        BrowserSpaceSwitcherScrollingSegments(
            spaces: browser.availableSpaces.map(BrowserSpaceIdentity.init(space:)),
            selectedSpaceID: browser.selectedSpaceID,
            reorderState: sidebarInteraction.sidebarReorderState,
            metrics: capabilities.spacePickerMetrics,
            iconSizing: appearance.spaceIconSizing,
            chosenIconScale: appearance.spaceIconScale,
            selectSpace: selectSpace
        )
        // Icons and dots cross-fade, and the switcher eases to its new width.
        .animation(CrestMotion.styleChange.unlessReducingMotion(reduceMotion), value: appearance.shownSpaceIcons)
    }
}
