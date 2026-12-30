import SwiftUI

/// Touch keeps the capsule appearance, using the same progress-driven buttons
/// and fading ends as the compact desktop lane.
struct BrowserSpaceSwitcherScrollingSegments: View {
    // MARK: - Variables

    let spaces: [BrowserSpaceIdentity]
    let selectedSpaceID: UUID
    let reorderState: BrowserSidebarReorderState
    let metrics: BrowserSpacePickerMetrics
    let iconSizing: SpaceIconSizing
    let chosenIconScale: Double
    let selectSpace: (UUID) -> Void

    // MARK: - Actions - Drawing

    var body: some View {
        GeometryReader { geometry in
            let base: CrestSpaceIconPickerStyle =
                BrowserDeviceAppearanceStore.shared.shownSpaceIcons.showsDots ? .touch.dotted() : .touch
            let scale = iconSizing.scale(
                chosen: chosenIconScale, spaceCount: spaces.count, style: base, width: geometry.size.width)
            let style = base.scaled(by: scale)
            BrowserSpaceSwitcherCompactPicker(
                spaces: spaces, selectedSpaceID: selectedSpaceID,
                reorderState: reorderState, metrics: metrics.scaled(by: scale), selectSpace: selectSpace,
                width: geometry.size.width, style: style)
        }
        .frame(
            height: CrestSpaceIconPickerStyle.touch.scaled(
                by: iconSizing.largestScale(chosen: chosenIconScale)
            ).height
        )
        .padding(.horizontal, BrowserSpaceSwitcherLayout.scrollingTrackHorizontalInset)
        .padding(.top, BrowserSpaceSwitcherLayout.scrollingTrackTopInset)
    }
}
