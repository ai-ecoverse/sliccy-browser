import SwiftUI

/// The split's chevron: forward while the split is one row and down while its
/// tabs are listed, whichever way the language reads.
struct BrowserSidebarSplitGroupChevron: View {
    // MARK: - Variables

    let isListed: Bool
    let glyphSize: CGFloat

    @Environment(\.layoutDirection) private var layoutDirection

    private var rotation: Angle {
        guard isListed else { return .zero }
        return .degrees(layoutDirection == .rightToLeft ? -90 : 90)
    }

    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.system(size: glyphSize, weight: .bold))
            .foregroundStyle(.secondary)
            .rotationEffect(rotation)
    }
}
