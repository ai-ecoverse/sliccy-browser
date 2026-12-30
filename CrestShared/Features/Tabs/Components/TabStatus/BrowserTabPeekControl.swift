import SwiftUI

/// Presses on the peeked site's icon, which the favicon draws: a button over
/// the icon, above the row's or tile's own gestures.
struct BrowserTabPeekControl: View {
    // MARK: - Static Variables

    /// The least the button answers around the icon's middle, at default
    /// density, as a corner badge does.
    private static let hitTarget = BrowserTabStatusBadge.hitTarget

    // MARK: - Variables

    let mark: BrowserTabStatusMark
    let tab: BrowserTabStatusSource
    /// Where the tab's favicon stands.
    let icon: CGRect
    let arrangement: BrowserTabPeekArrangement

    @State private var isHovering = false

    // MARK: - Body

    var body: some View {
        let size = min(icon.width, icon.height)
        let shown = size * arrangement.front.scale
        let target = max(shown, Self.hitTarget * size / TabFaviconMetrics.defaultSize)
        BrowserTabStatusControl(mark: mark, tab: tab) {
            RoundedRectangle(cornerRadius: shown * DesignTabPeekPose.cornerShare, style: .continuous)
                .fill(isHovering ? CrestColor.hover : .clear)
                .frame(width: shown, height: shown)
                .onHover { isHovering = $0 }
                .frame(width: target, height: target)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .position(
            x: icon.midX + arrangement.front.offset.width * size,
            y: icon.midY + arrangement.front.offset.height * size)
    }
}
