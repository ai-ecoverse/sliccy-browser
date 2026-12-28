import SwiftUI

extension EnvironmentValues {
    /// The layout the sidebar stands in, and how what it holds moves into a
    /// new one, or nil outside the window's stage.
    @Entry var browserSidebarArrangement: BrowserSidebarArrangement? = nil
}

/// The layout the sidebar stands in, and the spring along which what it holds
/// moves to its places in a new one, or nil to move it at once.
struct BrowserSidebarArrangement {
    let layout: DeviceLayout?
    let spring: Spring?
}

/// The sidebar as its own hosting view draws it: at its edge of the window,
/// in the place it shows in, without SwiftUI moving it there.
struct BrowserShellStageSidebar<Content: View>: View {
    // MARK: - Variables

    let edge: HorizontalEdge
    /// Where the sidebar shows, or last showed while it is put away.
    let presentation: BrowserSidebarPresentation
    /// How the sidebar takes the look of a new place: along the move for one
    /// in view, or at once, nil, for one out of view.
    let look: Animation?
    /// The layout the sidebar's pieces stand in, and how they move to their
    /// places in a new one: along the move for a sidebar that keeps its
    /// place, or at once, nil, for one the stage fades into a new one.
    let arrangement: DeviceLayout?
    let rearrangement: Spring?
    let content: Content

    // MARK: - Actions - Presentation

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edge == .leading ? .leading : .trailing)
            // The stage carries the sidebar away past its edge and hides it;
            // inside, the sidebar keeps the place it shows in.
            .environment(\.browserSidebarStagedPresentation, presentation)
            .animation(look, value: presentation)
            .animation(rearrangement.map { Animation.spring($0) }, value: arrangement)
            .environment(
                \.browserSidebarArrangement, BrowserSidebarArrangement(layout: arrangement, spring: rearrangement))
    }
}
