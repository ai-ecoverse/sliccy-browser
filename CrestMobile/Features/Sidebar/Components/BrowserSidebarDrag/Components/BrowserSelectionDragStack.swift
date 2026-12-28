import SwiftUI

/// What a drag of several picked rows looks like under the finger: the row it
/// was lifted by over the edges of the rest, with how many tabs it carries.
struct BrowserSelectionDragStack<Content: View>: View {
    // MARK: - Static Variables

    /// How far each plate below shows past the one over it, and how much
    /// narrower it is on each side.
    private static var plateDrop: CGFloat { 5 }
    private static var plateInset: CGFloat { 7 }
    /// The most plates that show below the row, however many it carries.
    private static var mostPlates: Int { 2 }

    // MARK: - Variables

    let count: Int
    @ViewBuilder let content: Content

    private var plates: Int { min(count - 1, Self.mostPlates) }

    // MARK: - Actions - Drawing

    var body: some View {
        content
            .overlay(alignment: .topTrailing) {
                BrowserSelectionDragBadge(count: count)
                    .modifier(SurfaceToneAppearance())
                    .padding(CrestSpacing.small + CrestSpacing.extraExtraSmall)
            }
            .background {
                ZStack {
                    ForEach((1...plates).reversed(), id: \.self) { plate in
                        self.plate
                            .padding(.horizontal, Self.plateInset * CGFloat(plate))
                            .offset(y: Self.plateDrop * CGFloat(plate))
                    }
                }
                .modifier(SurfaceToneAppearance())
            }
            // The picture takes only what lies in its bounds.
            .padding(.bottom, Self.plateDrop * CGFloat(plates))
    }

    private var plate: some View {
        let shape = RoundedRectangle(cornerRadius: BrowserSidebarMetrics.layerCornerRadius(), style: .continuous)
        return CrestSurfaceLayer(shape: shape)
            .overlay { shape.strokeBorder(CrestColor.subtleBorder, lineWidth: 0.5) }
    }
}

/// How many tabs the drag carries, in the text's own color, as the circles that
/// picked the rows are.
private struct BrowserSelectionDragBadge: View {
    // MARK: - Static Variables

    private static let height: CGFloat = 22

    // MARK: - Variables

    let count: Int

    @Environment(\.colorScheme) private var colorScheme

    // MARK: - Actions - Drawing

    var body: some View {
        Text(count, format: .number)
            .font(CrestTypography.compactMetadata.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(Color.primary.perceptualForeground(in: colorScheme))
            .padding(.horizontal, CrestSpacing.extraSmall)
            .frame(minWidth: Self.height, minHeight: Self.height)
            .background { Capsule().fill(Color.primary) }
    }
}

#if DEBUG
    #Preview("Three tabs") {
        BrowserSelectionDragStack(count: 3) {
            RoundedRectangle(cornerRadius: 14).fill(.background).frame(width: 280, height: 44)
        }
        .padding()
    }
#endif
