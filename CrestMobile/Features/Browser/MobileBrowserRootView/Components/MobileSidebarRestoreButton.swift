import SwiftUI

/// The glass chevron a hidden sidebar leaves at the bottom of its side, which
/// brings it back.
struct MobileSidebarRestoreButton: View {
    // MARK: - Variables

    let edge: HorizontalEdge
    let restoreSidebar: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Actions - Drawing

    var body: some View {
        MobileCompactIconButton(
            title: String(localized: "Show Sidebar"),
            systemImage: edge == .leading ? "chevron.forward" : "chevron.backward",
            action: restoreSidebar
        )
        .font(.system(size: MobileBrowserChromeLayout.compactToolbarSymbolSize, weight: .semibold))
        .accessibilityIdentifier("restore-sidebar")
        // It stands over the page, or over a split's card, which a tap on it
        // must not choose.
        .modifier(BrowserPlatformObservedTapModifier(claimsTaps: true) {})
        .padding(MobileBrowserChromeLayout.compactToolbarHorizontalPadding)
        .transition(
            reduceMotion
                ? .opacity : .scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
    }
}

#if DEBUG
    #Preview("Both sides") {
        HStack {
            MobileSidebarRestoreButton(edge: .leading, restoreSidebar: {})
            Spacer()
            MobileSidebarRestoreButton(edge: .trailing, restoreSidebar: {})
        }
    }
#endif
