import SwiftUI

/// The scheme-aware semantic layer over `CrestBrandPalette`.
///
/// `CrestBrandPalette` holds the fixed paper-and-ink identity used by the
/// website and by light-only editorial surfaces. `CrestBrandTheme` names the
/// *roles* those hues play and flips each role between light and dark, so
/// Crest-authored chrome can adopt the brand without hardcoding an appearance.
///
/// The core's `DesignBrandTheme` holds each role's pair. Dark variants keep the
/// light hue and lift luminance only as far as legibility demands: cream gives
/// way to cinder, the warm near-black, and paper's surface to charcoal, so dark
/// grounds read in black and white rather than Crest's blues, and Crest blue is
/// lifted so it stays readable on cinder without reading as a different colour.
/// Every pair clears WCAG AA for text (4.5:1) or non-text (3:1) in both schemes.
enum CrestBrandTheme {
    // MARK: - Static Variables

    static let accentLightComponents = DesignBrandTheme.accent.light
    static let surfaceLightComponents = DesignBrandTheme.surface.light
    static let surfaceDarkComponents = DesignBrandTheme.surface.dark

    /// Brand accent for interactive emphasis and tint. It is scoped to the 3:1
    /// non-text minimum, which is all a fill, a stroke or a glyph needs.
    static let accent = dynamic(.accent)
    /// The fill of the one action that leads on, under white text.
    static let action = dynamic(.action)
    /// The accent when it is *text* rather than a tint: a text-only control,
    /// such as `CrestButtonStyle`'s `.tertiary` and `.destructive` roles or a
    /// selected palette row's action.
    static let accentText = dynamic(.accentText)
    /// The page the content sits on: cream in the light, and in the dark the
    /// warm near-black under charcoal panels, never Crest's blues.
    static let canvas = dynamic(.canvas)
    /// A raised card or panel on the canvas: paper, or charcoal in the dark.
    static let surface = dynamic(.surface)
    /// A flyout floating over a page or the window: paper in the light,
    /// charcoal in the dark, opaque so nothing behind it shows through.
    static let flyout = dynamic(.flyout)
    /// Display and body text on `canvas` or `surface`.
    static let textDisplay = dynamic(.textDisplay)
    /// Small caps labels over a section or a group.
    static let label = dynamic(.label)
    /// Hairline separators and control borders.
    static let line = dynamic(.line)

    // MARK: - Actions - Resolving

    /// The role values as flat colors, for surfaces that already know which
    /// appearance they render in.
    static func accent(_ colorScheme: ColorScheme) -> Color {
        flat(.accent, colorScheme)
    }

    static func textDisplay(_ colorScheme: ColorScheme) -> Color {
        flat(.textDisplay, colorScheme)
    }

    static func line(_ colorScheme: ColorScheme) -> Color {
        flat(.line, colorScheme)
    }

    private static func flat(_ role: DesignBrandTheme, _ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? role.dark.color.opacity(role.darkAlpha) : role.light.color.opacity(role.lightAlpha)
    }

    // MARK: - Actions - Construction

    private static func dynamic(_ role: DesignBrandTheme) -> Color {
        CrestPlatformDynamicColor.make(
            light: role.light, lightOpacity: role.lightAlpha, dark: role.dark, darkOpacity: role.darkAlpha)
    }
}
