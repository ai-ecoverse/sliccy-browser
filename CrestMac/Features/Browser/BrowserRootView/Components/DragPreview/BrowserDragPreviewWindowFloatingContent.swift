import SwiftUI

/// The one root view the drag preview window hosts, whichever kind of thing is
/// travelling on the pointer.
///
/// It exists so the host owns a single `NSHostingView` for the life of a window
/// rather than a generic one per kind of lift: the panel, the hosting view, and
/// the appearance are the same machinery for a sidebar row and for a Split View
/// card, and only the art differs. Each case is that feature's own preview,
/// unchanged by being drawn somewhere else.
///
/// The canvas counts from the panel's left edge, so it is placed left to right
/// in every language, and each preview gets the ambient direction back.
struct BrowserDragPreviewWindowFloatingContent: View {
    let presentation: BrowserDragPreviewWindowPresentation

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        preview
            .environment(\.layoutDirection, layoutDirection)
            .frame(width: presentation.canvasFrame.width, height: presentation.canvasFrame.height)
            .offset(x: presentation.canvasFrame.minX, y: presentation.canvasFrame.minY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private var preview: some View {
        switch presentation.content {
        case .sidebarLift(let sidebar)?:
            BrowserSidebarLiftFloatingPreview(
                subject: sidebar.subject,
                favicons: sidebar.favicons,
                lift: sidebar.lift,
                reduceMotion: sidebar.reduceMotion,
                selectedTabID: sidebar.selectedTabID,
                loadedTabIDs: sidebar.loadedTabIDs
            )
        case .splitCardLift(let card)?:
            BrowserSplitCardLiftFloatingPreview(content: card)
        case .extensionTileLift(let tile)?:
            BrowserExtensionTileLiftFloatingPreview(content: tile)
        case nil:
            EmptyView()
        }
    }
}
