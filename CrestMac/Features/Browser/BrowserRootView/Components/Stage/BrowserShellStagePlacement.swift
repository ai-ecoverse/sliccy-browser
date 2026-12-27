import SwiftUI

/// Where the stage puts the page and the sidebar for one place of the
/// sidebar.
struct BrowserShellStagePlacement: Equatable {
    // MARK: - Variables

    let presentation: BrowserSidebarPresentation
    let width: CGFloat
    let edge: HorizontalEdge

    // MARK: - Actions - Layout

    /// The width the page leaves the sidebar on its side.
    var reserve: CGFloat {
        presentation.reservedWidth(for: width)
    }

    /// The place the sidebar draws itself in here: where it shows, or, put
    /// away, where it last showed, `shown`.
    func drawnPresentation(lastShown shown: BrowserSidebarPresentation) -> BrowserSidebarPresentation {
        presentation.showsSidebar ? presentation : shown
    }

    /// The width of a sidebar drawn as `drawn`, with the margin a floating
    /// card keeps around it.
    func region(drawnAs drawn: BrowserSidebarPresentation) -> CGFloat {
        drawn == .docked ? width : BrowserSidebarPresentation.floatingHoverRegionWidth(sidebarWidth: width)
    }

    /// How far a sidebar drawn as `drawn` stands out past its edge: nothing
    /// while it shows, its whole region while it is put away.
    func retreat(drawnAs drawn: BrowserSidebarPresentation) -> CGFloat {
        presentation.showsSidebar ? 0 : region(drawnAs: drawn)
    }

    /// Whether the sidebar lies along the window's left in `direction`.
    func liesOnLeft(in direction: LayoutDirection) -> Bool {
        (edge == .leading) == (direction == .leftToRight)
    }
}
