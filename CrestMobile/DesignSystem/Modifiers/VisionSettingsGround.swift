import SwiftUI

extension View {
    /// Lays charcoal under Settings in a tab on visionOS, where `space` has
    /// colors that ask for dark text. Elsewhere Settings brings a ground of
    /// its own.
    ///
    /// Settings reads in the window's scheme, which visionOS keeps dark, and
    /// its lists are clear there, so its white text would lie on the Space's
    /// own colors. The system draws the page's title, its menus and its
    /// disabled rows white in any scheme, so dark text wouldn't reach them.
    func mobileSettingsGround(over space: SpaceModel?) -> some View {
        #if os(visionOS)
            modifier(VisionSettingsGround(space: space))
        #else
            self
        #endif
    }
}

#if os(visionOS)
    private struct VisionSettingsGround: ViewModifier {
        // MARK: - Variables

        let space: SpaceModel?

        @Environment(\.colorScheme) private var colorScheme

        /// Whether the Space's colors are too light for Settings' white text.
        private var needsGround: Bool {
            space?.shown.paint.colorScheme(over: colorScheme) == .light
        }

        // MARK: - Actions - Drawing

        func body(content: Content) -> some View {
            content.background {
                if needsGround { CrestBrandTheme.surface }
            }
        }
    }
#endif
