import SwiftUI

/// Has a Deck come to rest with a card in its middle, however far a finger
/// sends it.
///
/// It goes by the cards' own width, as every card is as wide as the next.
/// SwiftUI's own rule finds no card in a line inside the Space pager and lets
/// it stop between two.
struct BrowserOpenTabDeckStops: ScrollTargetBehavior {
    // MARK: - Variables

    /// How far apart two neighboring cards start.
    let stride: CGFloat
    let count: Int

    // MARK: - Actions - Resting

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard stride > 0, count > 0 else { return }
        let nearest = (target.rect.minX / stride).rounded()
        target.rect.origin.x = min(max(nearest, 0), CGFloat(count - 1)) * stride
    }
}
