import SwiftUI

/// The bars to start from, each as a small drawing of what this screen shows
/// of it. The one the bar is now has a ring.
struct MobileBarPresetRow: View {
    // MARK: - Static Variables

    private static let nameGap: CGFloat = 5

    // MARK: - Variables

    let bar: MobileBarModel

    // MARK: - Actions - Drawing

    var body: some View {
        if let facts = bar.facts {
            HStack(alignment: .top, spacing: CrestSpacing.extraSmall) {
                ForEach(bar.presets, id: \.preset) { choice($0, facts: facts) }
            }
        }
    }

    private func choice(_ offer: BarPresetOffer, facts: BarFacts) -> some View {
        VStack(spacing: Self.nameGap) {
            CrestSelectableCard(
                isSelected: offer.isCurrent, accessibilityLabel: Text(offer.preset.title), density: .miniature
            ) {
                bar.apply(offer.preset)
            } content: {
                MobileBarMiniature(fitted: offer.fitted, facts: facts)
            }
            .accessibilityIdentifier("bar-preset-" + offer.preset.name)
            // The card already says the name.
            Text(offer.preset.title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentShape(.rect)
                .onTapGesture { bar.apply(offer.preset) }
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }
}
