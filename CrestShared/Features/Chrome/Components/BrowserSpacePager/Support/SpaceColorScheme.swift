import SwiftUI

extension EnvironmentValues {
    /// The scheme the window draws in, under any Space's own: what controls
    /// that read the same on every Space wear.
    @Entry var deviceColorScheme: ColorScheme? = nil

    /// Whether a Space's plain icon lying on the Space's own colors takes the
    /// color of the text there, since its accent can't be told from them.
    @Entry var spaceIconTakesTextColor = false
}

/// Draws content in the scheme a Space's sidebar reads in over the window,
/// keeping the window's own scheme for the controls that read the same on
/// every Space.
///
/// The scheme follows the device's dark dimming, which a person drags. Working
/// it out here, rather than in the view that wraps the sidebar, keeps a drag to
/// this modifier: the sidebar under it re-renders only when the scheme itself
/// changes.
struct SpaceColorScheme: ViewModifier {
    /// The Space the content belongs to, or nil for none, which draws dark.
    let space: SpaceModel?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.deviceColorScheme) private var deviceColorScheme

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, space?.shown.paint.colorScheme(over: colorScheme) ?? .dark)
            .environment(\.deviceColorScheme, deviceColorScheme ?? colorScheme)
            .environment(\.spaceIconTakesTextColor, space?.shown.paint.iconShows(over: colorScheme) == false)
    }
}

/// Glass controls over a Space's sidebar, such as the address field, the
/// pins, the extension strip and the site controls they open, with their text,
/// in the scheme the device's material color gives them: as the Space reads,
/// light, dark, or as the window reads.
struct SurfaceToneAppearance: ViewModifier {
    @Environment(\.deviceColorScheme) private var deviceColorScheme
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            // The label color itself, not the Space ink a hierarchical style
            // would take its levels from.
            .foregroundStyle(Color.primary)
            .environment(\.spaceChromeForeground, nil)
            .environment(\.colorScheme, SurfaceTone.shownScheme(over: colorScheme, window: deviceColorScheme))
    }
}
