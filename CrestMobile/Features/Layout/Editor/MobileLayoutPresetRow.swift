import SwiftUI

/// The starting layouts, each a picture of this window as it would look, with
/// a ring around the one it has.
struct MobileLayoutPresetRow: View {
    // MARK: - Static Variables

    /// How wide a picture gets.
    private static let widths: ClosedRange<CGFloat> = 76...124
    /// The picture's own corners, which its ring follows.
    private static let radius = CrestSelectableCardDensity.miniature.cornerRadius ?? CrestRadius.control

    // MARK: - Variables

    let model: MobileWindowLayoutModel
    let appearance: DeviceAppearance
    let space: SpaceModel?
    let window: CGSize
    /// The side whose buttons the system lays along the window's top instead.
    let columnAcross: LayoutEdge?

    // MARK: - Actions - Drawing

    var body: some View {
        LazyVGrid(
            columns: [
                GridItem(
                    .adaptive(minimum: Self.widths.lowerBound, maximum: Self.widths.upperBound),
                    spacing: CrestSpacing.medium, alignment: .top)
            ],
            alignment: .leading, spacing: CrestSpacing.medium
        ) {
            ForEach(model.presets, id: \.preset) { offer in
                VStack(spacing: CrestSpacing.small) {
                    CrestSelectableCard(
                        isSelected: offer.isCurrent, accessibilityLabel: Text(offer.preset.title), density: .miniature
                    ) {
                        model.editing.start { model.apply(offer.preset) }
                    } content: {
                        MobileLayoutMiniature(
                            layout: offer.layout, look: offer.preset.look ?? appearance.openTabsLook, space: space,
                            window: window, columnAcross: columnAcross
                        )
                        .clipShape(.rect(cornerRadius: Self.radius, style: .continuous))
                    }
                    Text(offer.preset.title)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}
