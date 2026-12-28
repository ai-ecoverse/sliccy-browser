import SwiftUI

extension Color {
    // MARK: - Actions - Contrast

    /// White or black, whichever a glyph or a count reads better in over this
    /// color in `colorScheme`, as the core measures a mark on its tile.
    func readableForeground(colorScheme: ColorScheme) -> Color {
        solid(in: colorScheme).markTone.color
    }

    /// White or black, whichever a glyph or a count reads better in over this
    /// color as `environment` resolves it.
    func readableForeground(environment: EnvironmentValues) -> Color {
        BrandColor(resolve(in: environment)).markTone.color
    }

    /// White or black, whichever reads better over this color in
    /// `colorScheme` as APCA measures it, as every Space's text is measured.
    func perceptualForeground(in colorScheme: ColorScheme) -> Color {
        solid(in: colorScheme).readableTone.color
    }

    private func solid(in colorScheme: ColorScheme) -> BrandColor {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme
        return BrandColor(resolve(in: environment))
    }
}

extension SpaceTextTone {
    // MARK: - Variables

    /// The color a mark or text of this tone draws in.
    fileprivate var color: Color { readsLight ? .white : .black }
}
