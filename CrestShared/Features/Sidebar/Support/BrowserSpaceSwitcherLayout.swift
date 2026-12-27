import CoreGraphics
import Foundation

/// How the Space pickers are sized and scroll to the shown Space.
enum BrowserSpaceSwitcherLayout {
    static let overflowButtonWidth = CrestSpaceIconPickerMetrics.overflowButtonWidth

    /// VoiceOver reads the picker before what stands after it.
    static let pickerAccessibilityPriority: Double = 2

    /// The inset that lines the scrolling track up with the sidebar's rows,
    /// and the gap between it and the chrome above.
    static let scrollingTrackHorizontalInset = CrestSpacing.medium
    static let scrollingTrackTopInset: CGFloat = 6

    /// The active Space is the semantic scroll target. Falling back to the
    /// first surviving identity keeps a transient removal repair navigable
    /// without introducing a second selection model in the view.
    static func compactScrollTarget(
        spaceIDs: [UUID],
        selectedSpaceID: UUID
    ) -> UUID? {
        guard !spaceIDs.isEmpty else { return nil }
        return spaceIDs.contains(selectedSpaceID)
            ? selectedSpaceID
            : spaceIDs.first
    }
}

struct BrowserSpaceSwitcherCompactAllocation: Equatable, Sendable {
    let pickerViewportWidth: CGFloat
    let pickerContentWidth: CGFloat
    var overflowButtonWidth: CGFloat = BrowserSpaceSwitcherLayout.overflowButtonWidth

    var usesOverflow: Bool {
        pickerContentWidth > pickerViewportWidth
    }

    var scrollViewportWidth: CGFloat {
        max(0, pickerViewportWidth - (usesOverflow ? 2 * overflowButtonWidth : 0))
    }

}
