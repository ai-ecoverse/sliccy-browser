import Foundation

/// One go at scrolling a page, and what it says of the page's bar: a finger
/// going down the page puts the bar away, going back up brings it back, and it
/// always shows where the page starts and ends.
struct MobileBarScrollRun {
    // MARK: - Static Variables

    /// How far down a finger scrolls in one go before the bar leaves.
    private static let hidesAfter: CGFloat = 48
    /// How far up a finger scrolls in one go before the bar returns.
    private static let returnsAfter: CGFloat = 24
    /// How much of a page has to have gone by before its bar leaves.
    private static let roomAtTop: CGFloat = 60
    /// How far a page has to scroll in all for its bar to leave.
    private static let leastToScroll: CGFloat = 200
    /// How near to the page's top or end counts as there.
    private static let slackAtEnds: CGFloat = 8

    // MARK: - Types

    /// How far down a page is, of how far it can go. A bounce past either end
    /// counts for nothing.
    struct Place {
        let offset: CGFloat
        let length: CGFloat

        /// Whether the bar shows here however the page got here.
        var alwaysShowsBar: Bool { isAtTop || length < leastToScroll || offset >= length - slackAtEnds }

        /// Whether the page is at its top, or too short for its bar to leave.
        fileprivate var showsBarWhileMoving: Bool { isAtTop || length < leastToScroll }

        private var isAtTop: Bool { offset <= slackAtEnds }

        init(offset: CGFloat, length: CGFloat) {
            self.length = max(length, 0)
            self.offset = min(max(offset, 0), self.length)
        }
    }

    // MARK: - Variables

    /// Whether the bar is away, as far as the scrolling has said.
    private(set) var hidesBar = false
    /// How far the page went since it last turned, down counting up from zero.
    private var travel: CGFloat = 0
    private var lastOffset: CGFloat?
    /// Whether the bar may have come back by another way, such as a tap, so
    /// the next time it should leave is said again.
    private var saysHidingAgain = false

    // MARK: - Actions

    /// A finger starts on the page.
    mutating func begin() {
        travel = 0
        saysHidingAgain = true
    }

    /// A finger scrolled the page to `place`. Answers whether the bar is to
    /// hide now, or nil where it stays as it is.
    mutating func scrolled(to place: Place) -> Bool? {
        guard !place.showsBarWhileMoving else { return rested(at: place) }
        defer { lastOffset = place.offset }
        let step = place.offset - (lastOffset ?? place.offset)
        if step * travel < 0 { travel = 0 }
        travel += step
        if travel > Self.hidesAfter, place.offset > Self.roomAtTop { return answer(true) }
        if travel < -Self.returnsAfter { return answer(false) }
        return nil
    }

    /// The page moved to `place` by itself, which counts for nothing.
    mutating func moved(to place: Place) {
        travel = 0
        lastOffset = place.offset
    }

    /// The page came to rest at `place`. Answers as `scrolled(to:)` does.
    mutating func rested(at place: Place) -> Bool? {
        moved(to: place)
        return place.alwaysShowsBar ? answer(false) : nil
    }

    /// `hides`, or nil where it was said already.
    private mutating func answer(_ hides: Bool) -> Bool? {
        guard hides != hidesBar || (hides && saysHidingAgain) else { return nil }
        hidesBar = hides
        saysHidingAgain = false
        return hides
    }
}
