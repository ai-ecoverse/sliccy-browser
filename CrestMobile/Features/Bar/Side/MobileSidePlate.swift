import SwiftUI

/// Buttons of the column that stand over one another on one piece of glass,
/// which fills from its foot while what they act on loads.
struct MobileSidePlate<Buttons: View>: View {
    // MARK: - Variables

    /// How far a page has loaded, or nil while none does.
    var loadingProgress: Double?
    @ViewBuilder let buttons: () -> Buttons

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(spacing: 0, content: buttons)
            .frame(width: MobileSideLayout.columnWidth)
            .background {
                Rectangle()
                    .fill(.tint.opacity(isLoading ? BrowserSidebarAddressFieldMetrics.loadingFillOpacity : 0))
                    .scaleEffect(y: loadingFill, anchor: .bottom)
                    .clipShape(.capsule)
                    .animation(CrestMotion.loadingProgress.unlessReducingMotion(reduceMotion), value: loadingFill)
            }
            .crestInteractiveGlass(in: .capsule)
    }

    private var isLoading: Bool { loadingProgress != nil }

    /// How much of the glass is filled, a little from the start so a page
    /// that has only begun to load shows it.
    private var loadingFill: CGFloat {
        loadingProgress.map { CGFloat(min(max($0, 0.04), 1)) } ?? 0
    }
}
