import SwiftUI

/// Lays a selected pin's icon on a plate of Crest's surface in the opposite
/// tone where the core finds its selection would hide the icon, as the White
/// selection does a white icon, or its own yellow tint a yellow one.
/// A pin at rest, or selected on the bare material, shows its icon as it is.
/// The tile keeps its color; only the icon gains the plate.
struct PinnedTabIconPlate: ViewModifier {
    // MARK: - Static Variables

    private static let plates = CoreAnswerTable<PinnedIconPlate>(capacity: 256)

    // MARK: - Variables

    /// The colors the icon is seen in, or nil while they are unknown or the
    /// pin shows no favicon.
    let palette: FaviconPalette?
    /// The icon's side.
    let size: CGFloat
    /// How far the plate reaches past the icon on each side.
    let inset: CGFloat

    @Environment(\.browserTabSelectionGround) private var ground

    // MARK: - Body

    func body(content: Content) -> some View {
        content
            .background {
                if let scheme = plateScheme {
                    let side = size + 2 * inset
                    RoundedRectangle(cornerRadius: TabFaviconMetrics.cornerRadius(for: side), style: .continuous)
                        .fill(CrestBrandTheme.surface)
                        .frame(width: side, height: side)
                        .environment(\.colorScheme, scheme)
                }
            }
    }

    // MARK: - Actions - Contrast

    /// The scheme of the plate the core gives the icon, or nil where its
    /// selection lays nothing under it or it reads on what the selection lays.
    private var plateScheme: ColorScheme? {
        guard let palette, let ground else { return nil }
        let question = PinnedIconPlate(
            prominent: palette.prominent, ground: BrandColor(ground.resolve(in: EnvironmentValues())))
        return Self.plates.answer(to: question).text?.colorScheme
    }
}

extension PinnedIconPlate: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(prominent)
        hasher.combine(ground)
    }
}
