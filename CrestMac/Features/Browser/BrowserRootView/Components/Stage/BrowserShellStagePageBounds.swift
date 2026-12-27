import SwiftUI

/// The page's area as the window's other layers read it: where the page
/// settles, given at once rather than frame by frame.
struct BrowserShellStagePageBounds: View {
    // MARK: - Variables

    let placement: BrowserShellStagePlacement
    var insets = BrowserShellStageInsets.none

    // MARK: - Actions - Presentation

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: leadingWidth)
            Color.clear
                .anchorPreference(key: BrowserRootPageBoundsKey.self, value: .bounds) { $0 }
                .padding(.top, insets.top)
                .padding(.bottom, insets.bottom)
            Color.clear.frame(width: trailingWidth)
        }
        .transaction { $0.animation = nil }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var leadingWidth: CGFloat {
        placement.edge == .leading ? placement.reserve : insets.secondaryRoom
    }

    private var trailingWidth: CGFloat {
        placement.edge == .trailing ? placement.reserve : insets.secondaryRoom
    }
}
