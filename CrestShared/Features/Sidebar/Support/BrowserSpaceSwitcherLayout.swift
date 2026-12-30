import CoreGraphics
import Foundation

/// How the Space pickers are sized and scroll to the shown Space.
enum BrowserSpaceSwitcherLayout {
    /// The most the track fades at an end that Spaces lie hidden past.
    static let overflowFade = CGFloat(DesignLayout.spaceSwitcherFade.points)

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
