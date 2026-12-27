import SwiftUI

/// A count of new things at a button's corner, in the badge colour. While
/// downloads run it wears their progress as a ring round itself
/// (``BrowserDownloadProgressRing``), and with nothing new to count it shows
/// the arrow of a download on its way.
struct BrowserUtilityNotificationBadge: View {
    // MARK: - Static Variables

    /// The width of the ring that shows the running downloads' progress.
    private static let progressLineWidth: CGFloat = 1.5
    /// The room between the badge and its ring.
    private static let progressGap: CGFloat = 1.5
    /// How far the ring stands out past the badge.
    static let ringReach = progressGap + progressLineWidth

    // MARK: - Variables

    let count: Int
    let tint: Color
    /// The running downloads' finished fraction, or nil while it cannot be
    /// known or none runs.
    let progress: Double?
    /// Whether downloads are running, which rings the badge even while their
    /// size cannot be known.
    var isTransferring = false

    // MARK: - Actions - Drawing

    var body: some View {
        label
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .browserReadableForeground(over: tint)
            .padding(.horizontal, CrestSpacing.extraSmall)
            .frame(
                minWidth: BrowserUtilitySwitcherLayout.notificationBadgeMinimumSize,
                minHeight: BrowserUtilitySwitcherLayout.notificationBadgeMinimumSize
            )
            .background(tint, in: .capsule)
            .background {
                if isTransferring || progress != nil {
                    // Round the badge, outside the frame it is placed by.
                    BrowserDownloadProgressRing(fraction: progress, tint: tint, lineWidth: Self.progressLineWidth)
                        .padding(-(Self.progressGap + Self.progressLineWidth))
                        .transition(.opacity)
                }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var label: some View {
        if count > 0 {
            Text("\(min(count, 99))")
        } else {
            Image(systemName: "arrow.down")
        }
    }
}
