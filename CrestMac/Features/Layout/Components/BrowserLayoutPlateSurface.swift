import SwiftUI

/// What a layout control's plate stands on as it grows into its list, the
/// Space Selector's or the Extensions button's: Crest's flyout surface, in
/// the appearance Crest's windows have, with its hairline and shadow, filling
/// in as the plate grows. The plate's labels read in that appearance too,
/// whatever ink the Space gives the control.
struct BrowserLayoutPlateSurface: ViewModifier {
    // MARK: - Variables

    /// Whether the plate stands grown, rather than as its control.
    let isGrown: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.deviceColorScheme) private var deviceColorScheme

    // MARK: - Actions - Presentation

    func body(content: Content) -> some View {
        let scheme = deviceColorScheme ?? colorScheme
        let shape = BrowserLayoutSpaceSelector.fieldShape
        content
            .foregroundStyle(CrestBrandTheme.textDisplay(scheme))
            .tint(CrestBrandTheme.accent(scheme))
            .environment(\.colorScheme, scheme)
            .background {
                shape
                    .fill(CrestBrandTheme.flyout)
                    .overlay { shape.strokeBorder(CrestBrandTheme.line(scheme), lineWidth: 0.5) }
                    .environment(\.colorScheme, scheme)
                    .opacity(isGrown ? 1 : 0)
                    .crestElevation(isGrown ? .floatingPage : nil)
            }
    }
}
