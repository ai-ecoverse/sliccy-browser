import SwiftUI

/// One way a group's buttons may share their room, as a small picture of it
/// over its name, which a click chooses.
struct BrowserLayoutSplitTile: View {
    // MARK: - Static Variables

    private static let picture = CGSize(width: 44, height: 28)
    private static let gap: CGFloat = 2
    private static let radius: CGFloat = 3

    // MARK: - Variables

    let offer: LayoutSplitOffer
    let choose: () -> Void

    @State private var isHovering = false

    // MARK: - Actions - Presentation

    var body: some View {
        Button(action: choose) {
            VStack(spacing: CrestSpacing.extraSmall) {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(offer.cells.enumerated()), id: \.offset) { _, cell in
                        RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
                            .fill(offer.isCurrent ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                            .frame(
                                width: cell.width * Self.picture.width - Self.gap,
                                height: cell.height * Self.picture.height - Self.gap
                            )
                            .padding(.leading, cell.x * Self.picture.width + Self.gap / 2)
                            .padding(.top, cell.y * Self.picture.height + Self.gap / 2)
                    }
                }
                .frame(width: Self.picture.width, height: Self.picture.height, alignment: .topLeading)
                Text(offer.split.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .padding(CrestSpacing.small)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .crestInteractiveSurface(
                isSelected: offer.isCurrent, isHovering: isHovering, cornerRadius: CrestRadius.control,
                showsRestingSurface: true)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel(Text(offer.split.title))
        .accessibilityAddTraits(offer.isCurrent ? .isSelected : [])
    }
}
