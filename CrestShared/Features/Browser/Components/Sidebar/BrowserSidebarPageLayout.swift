import SwiftUI

/// One stable page tree and sidebar tree for either physical side, shared by
/// desktop windows and the expanded or floating mobile shell.
struct BrowserSidebarPageLayout<Detail: View, Sidebar: View, Controls: View>: View {
    let presentation: BrowserSidebarPresentation
    let width: CGFloat
    let edge: HorizontalEdge
    /// What the page leaves free of the window beside its sidebar, such as the
    /// half of a folded display its cards take. What is laid over the page, as
    /// the command palette is, keeps to the rest with it.
    var detailInsets = EdgeInsets()
    @ViewBuilder let detail: Detail
    @ViewBuilder let sidebar: Sidebar
    @ViewBuilder let controls: Controls

    var body: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: 0) {
                BrowserRootSidebarLayoutReservation(
                    presentation: presentation, width: edge == .leading ? width : 0)
                detail.anchorPreference(key: BrowserRootPageBoundsKey.self, value: .bounds) { $0 }
                    .padding(detailInsets)
                    // The page changes its size once, as it does beside a
                    // docking sidebar, rather than on every frame.
                    .transaction(value: detailInsets) { $0.animation = nil }
                BrowserRootSidebarLayoutReservation(
                    presentation: presentation, width: edge == .trailing ? width : 0)
            }
            sidebar.frame(maxWidth: .infinity, alignment: edge == .leading ? .leading : .trailing)
            controls.frame(maxWidth: .infinity, alignment: edge == .leading ? .leading : .trailing)
        }
    }
}

struct BrowserRootPageBoundsKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}
