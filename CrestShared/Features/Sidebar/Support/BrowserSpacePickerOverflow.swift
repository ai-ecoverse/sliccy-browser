import CoreGraphics

/// How far a Space picker's lane fades at each end: as much as lies hidden
/// past it, up to the whole fade.
struct BrowserSpacePickerOverflow: Equatable {
    // MARK: - Variables

    private(set) var previousFade: CGFloat = 0
    private(set) var nextFade: CGFloat = 0

    // MARK: - Initializers

    /// A lane that shows every Space.
    init() {}

    /// A lane that shows `visibleRect` of Spaces `contentWidth` wide, counted
    /// from their leading end.
    init(visibleRect: CGRect, contentWidth: CGFloat) {
        previousFade = Self.fade(hiding: visibleRect.minX)
        nextFade = Self.fade(hiding: contentWidth - visibleRect.maxX)
    }

    // MARK: - Actions - Measuring

    /// The fade of an end that hides `length`, in whole points.
    private static func fade(hiding length: CGFloat) -> CGFloat {
        min(BrowserSpaceSwitcherLayout.overflowFade, max(0, length.rounded()))
    }
}
