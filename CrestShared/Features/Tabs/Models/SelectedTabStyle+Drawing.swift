import SwiftUI

extension SelectedTabStyle {
    // MARK: - Variables

    /// The color a selection's text is drawn in: ink on paper, else the
    /// label color of the material's scheme.
    var foreground: Color { liesOnPaper ? CrestBrandTheme.textDisplay : .primary }

    // MARK: - Actions - Drawing

    /// The sheet a selection in this style lies on, `opacity` opaque over
    /// `ground`, or nil where it lies on the device's material.
    func paper(opacity: Double, ground: Color? = nil) -> CrestPaperSheet? {
        liesOnPaper ? CrestPaperSheet(opacity: opacity, ground: ground) : nil
    }

    /// The scheme a selection's text reads in: light on paper, which is
    /// always light, else `materialScheme`, the one the device's material
    /// color gives the material.
    func contentScheme(onMaterial materialScheme: ColorScheme) -> ColorScheme {
        liesOnPaper ? .light : materialScheme
    }
}

extension TabAppearanceModel {
    // MARK: - Variables

    /// What a selection lies on where it is drawn. visionOS draws text in its
    /// own light over glass, never ink on paper, so there every selection lies
    /// on the material, whichever style the person chose.
    var drawnSelectedTabStyle: SelectedTabStyle {
        #if os(visionOS)
            .material
        #else
            selectedTabStyle
        #endif
    }
}
