#if SLICCY
    import SwiftUI

    /// The scheme-aware semantic layer over `CrestBrandPalette`, in Sliccy
    /// Browser's colors: Crest's roles, with SLICC red where Crest has its blue.
    ///
    /// `CrestBrandPalette` holds the fixed paper-and-ink identity used by the
    /// website and by light-only editorial surfaces. `CrestBrandTheme` names the
    /// *roles* those hues play and flips each role between light and dark, so
    /// Crest-authored chrome can adopt the brand without hardcoding an appearance.
    ///
    /// Crest reads each role's pair from the core's `DesignBrandTheme`; here
    /// `Role` holds Sliccy Browser's own. Dark variants keep the light hue and
    /// lift luminance only as far as legibility demands: the off-white gives way
    /// to cinder, the near-black, and paper's surface to charcoal, and SLICC red
    /// is lifted so it stays readable on cinder without reading as a different
    /// colour. Every pair clears WCAG AA for text (4.5:1) or non-text (3:1) in
    /// both schemes.
    enum CrestBrandTheme {
        // MARK: - Types

        /// The colors a role draws in, light and dark, as the core's
        /// `DesignBrandTheme` pairs Crest's.
        private struct Role {
            /// SLICC red, the color of anything a person can press or select,
            /// lifted for dark: the same hue with enough luminance to sit on
            /// cinder (5.7:1).
            static let accent = Role(
                light: CrestBrandPalette.crestBlueComponents, dark: DesignRgb(red: 240, green: 80, blue: 115))
            /// The accent as text, which has to clear 4.5:1 against `canvas`,
            /// `surface` and a selected row's accent wash. In light that takes
            /// SLICC red a shade deeper (about 5.6:1 on cream); on cinder it is
            /// lifted further than the tint.
            static let accentText = Role(
                light: DesignRgb(red: 196, green: 22, blue: 64), dark: DesignRgb(red: 255, green: 120, blue: 150))
            /// SLICC red in both schemes, which holds white text at about 4.6:1
            /// and still clears 3:1 against cinder. The lifted `accent` would
            /// leave white text short of 4.5:1 on it.
            static let action = Role(
                light: CrestBrandPalette.crestBlueComponents, dark: CrestBrandPalette.crestBlueComponents)
            static let canvas = Role(light: CrestBrandPalette.creamComponents, dark: CrestBrandPalette.cinderComponents)
            static let surface = Role(
                light: CrestBrandPalette.paperComponents, dark: CrestBrandPalette.charcoalComponents)
            /// Deep mango on cream (5.3:1), mango on cinder.
            static let label = Role(light: CrestBrandPalette.goldComponents, dark: CrestBrandPalette.butterComponents)
            static let textDisplay = Role(
                light: CrestBrandPalette.inkComponents, dark: CrestBrandPalette.paperComponents)
            /// The warm hairline on cream; the dark hairline is paper at a fifth,
            /// because paper on cinder loses definition faster than ink on paper.
            static let line = Role(
                light: CrestBrandPalette.hairlineComponents, dark: CrestBrandPalette.paperComponents, darkAlpha: 0.22)

            let light: DesignRgb
            let dark: DesignRgb
            var darkAlpha = 1.0
        }

        // MARK: - Static Variables

        static let accentLightComponents = Role.accent.light
        static let surfaceLightComponents = Role.surface.light
        static let surfaceDarkComponents = Role.surface.dark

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
        /// near-black under charcoal panels.
        static let canvas = dynamic(.canvas)
        /// A raised card or panel on the canvas: paper, or charcoal in the dark.
        static let surface = dynamic(.surface)
        /// A flyout floating over a page or the window: paper in the light,
        /// charcoal in the dark, opaque so nothing behind it shows through.
        static let flyout = dynamic(.surface)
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

        private static func flat(_ role: Role, _ colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? role.dark.color.opacity(role.darkAlpha) : role.light.color
        }

        // MARK: - Actions - Construction

        private static func dynamic(_ role: Role) -> Color {
            CrestPlatformDynamicColor.make(light: role.light, dark: role.dark, darkOpacity: role.darkAlpha)
        }
    }
#endif
