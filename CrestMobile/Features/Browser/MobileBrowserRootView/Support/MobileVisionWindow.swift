import SwiftUI

/// How large a window opens on visionOS and how small it gets. Its sidebar
/// always has room beside the page, and the toolbar under it, the only place
/// with every control, is never wider than the window.
enum MobileVisionWindowMetrics {
    static let defaultSize = CGSize(width: 1_280, height: 860)
    static let minimumSize = CGSize(width: 960, height: 560)
}

extension Scene {
    /// Opens the window at a page's shape on visionOS, and keeps it from
    /// getting narrower than its toolbar. Elsewhere the system sizes windows.
    func mobileBrowserWindowSizing() -> some Scene {
        #if os(visionOS)
            defaultSize(MobileVisionWindowMetrics.defaultSize)
                .windowResizability(.contentMinSize)
        #else
            self
        #endif
    }
}

extension View {
    /// The least room the window's content takes, which its size follows on
    /// visionOS.
    func mobileBrowserWindowMinimumSize() -> some View {
        #if os(visionOS)
            frame(
                minWidth: MobileVisionWindowMetrics.minimumSize.width,
                minHeight: MobileVisionWindowMetrics.minimumSize.height)
        #else
            self
        #endif
    }

    /// Takes down the toolbar visionOS hangs under the window while something
    /// covers the browser it acts on. It lies outside the window, so covering
    /// the window doesn't cover it.
    func mobileBrowserOrnament(isHidden: Bool) -> some View {
        #if os(visionOS)
            toolbarVisibility(isHidden ? .hidden : .automatic, for: .bottomOrnament)
        #else
            self
        #endif
    }
}
