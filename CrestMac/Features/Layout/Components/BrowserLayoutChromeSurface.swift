import SwiftUI

/// The empty chrome behind a layout's pieces: the window's title bar, which
/// moves the window, except in the layout editor, where a press on it picks
/// a piece up instead.
struct BrowserLayoutChromeSurface: View {
    // MARK: - Variables

    let isInEditor: Bool

    // MARK: - Actions - Presentation

    var body: some View {
        if isInEditor {
            BrowserWindowTitleBarControlArea()
                .accessibilityHidden(true)
        } else {
            BrowserWindowTitleBarSurface()
                .accessibilityHidden(true)
        }
    }
}
