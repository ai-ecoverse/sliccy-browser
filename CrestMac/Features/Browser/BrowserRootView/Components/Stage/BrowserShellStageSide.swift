import SwiftUI

/// The side across the window from the sidebar as its own hosting view draws
/// it: along its edge of the stage, which that view fills, so a list that
/// grows out of the side, as the Space Selector's does, stands over the page.
struct BrowserShellStageSide<Content: View>: View {
    // MARK: - Variables

    /// How wide the side stands.
    let width: CGFloat
    /// Whether the side stands along the stage's right edge rather than its
    /// left.
    let liesOnRight: Bool
    let content: Content

    @Environment(\.layoutDirection) private var direction

    // MARK: - Actions - Presentation

    var body: some View {
        content
            .frame(width: width)
            .frame(
                maxWidth: .infinity, maxHeight: .infinity,
                alignment: liesOnRight == (direction == .leftToRight) ? .trailing : .leading)
    }
}
