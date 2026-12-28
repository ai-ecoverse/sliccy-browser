import SwiftUI

/// The color presets a Space can take in one tap, each a small sidebar in
/// its Background with a dot of its Accent. A preset changes the colors and
/// keeps the icon. Setup's Space page and a Space's appearance in Settings
/// both show them under the Space's colors.
struct BrowserSpacePalettePicker: View {
    // MARK: - Static Variables

    /// The presets as the core paints them, which never change.
    private static let tiles = (try? CrestCore.answer(LookTiles()))?.palettes ?? []

    // MARK: - Variables

    /// The look of the Space the picker colors.
    @Binding var branding: SpaceBranding

    // MARK: - Actions - Drawing

    var body: some View {
        VStack(alignment: .leading, spacing: CrestSpacing.small) {
            Text("Presets")
                .crestCapsLabel()
                .accessibilityAddTraits(.isHeader)
            grid
        }
        .padding(.vertical, CrestSpacing.extraExtraSmall)
    }

    private var grid: some View {
        let worn = branding.choices.wornPalette
        return LazyVGrid(
            columns: [GridItem(.adaptive(minimum: BrowserSpacePalettePickerMetrics.column), spacing: 6)], spacing: 6
        ) {
            ForEach(Self.tiles, id: \.palette) { tile in
                let palette = tile.palette
                CrestSelectableCard(
                    isSelected: palette == worn, accessibilityLabel: Text(palette.title),
                    density: .compact, tint: nil
                ) {
                    branding = branding.edited(by: .paletteEdit(PaletteEdit(palette: palette)))
                } content: {
                    VStack(spacing: CrestSpacing.extraSmall) {
                        swatch(tile)
                        Text(palette.title)
                            .font(.caption2)
                            .lineLimit(1)
                            .foregroundStyle(.secondary)
                    }
                }
                .help(Text(palette.title))
                .accessibilityIdentifier("space-palette-\(palette.name)")
            }
        }
        .accessibilityIdentifier("space-palettes")
    }

    /// A short sidebar in the palette's Background, its Accent a dot where a
    /// Space's icon sits.
    private func swatch(_ tile: PaletteTilePaint) -> some View {
        RoundedRectangle(cornerRadius: BrowserSpacePalettePickerMetrics.cornerRadius, style: .continuous)
            .fill(tile.background.style)
            .overlay(alignment: .leading) {
                Circle()
                    .fill(tile.accent.style)
                    .frame(
                        width: BrowserSpacePalettePickerMetrics.accentDot,
                        height: BrowserSpacePalettePickerMetrics.accentDot
                    )
                    .padding(.leading, BrowserSpacePalettePickerMetrics.accentInset)
            }
            .overlay {
                RoundedRectangle(cornerRadius: BrowserSpacePalettePickerMetrics.cornerRadius, style: .continuous)
                    .strokeBorder(CrestBrandTheme.line, lineWidth: CrestLayout.hairline)
            }
            .frame(height: BrowserSpacePalettePickerMetrics.swatchHeight)
    }
}

enum BrowserSpacePalettePickerMetrics {
    static let column: CGFloat = 64
    static let swatchHeight: CGFloat = 24
    static let cornerRadius: CGFloat = 6
    static let accentDot: CGFloat = 10
    static let accentInset: CGFloat = 7
}
