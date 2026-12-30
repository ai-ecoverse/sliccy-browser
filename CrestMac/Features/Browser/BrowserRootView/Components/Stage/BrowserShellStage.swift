import SwiftUI

/// The page and the sidebar beside or over it, each in a hosting view of its
/// own, moved by the display's frame clock rather than by SwiftUI.
///
/// A sidebar that docks, hides or comes out changes the window's view tree
/// once, to where it ends; the stage then moves the page's edge and slides the
/// sidebar to meet it, frame by frame, without SwiftUI laying the window out
/// again on every one. The page still fits its width on each frame, as it
/// always has, and the sidebar draws where it settles, carried there by its
/// layer.
struct BrowserShellStage<Page: View, Sidebar: View, PageBar: View, Secondary: View, Over: View>:
    NSViewRepresentable
{
    // MARK: - Types

    typealias Stage = BrowserShellStageView<Page, Sidebar, PageBar, Secondary, Over>

    // MARK: - Variables

    let placement: BrowserShellStagePlacement
    let motion: BrowserShellStageMotion?
    let windowControls: BrowserWindowControlsAnchor
    /// Whether the page and the sidebar keep out of the pointer's and
    /// VoiceOver's way, as they do under the command palette and the Space
    /// manager: asked at each hit, so the shell isn't drawn again when it
    /// changes.
    let isInert: @MainActor () -> Bool
    let editsTopAddress: @MainActor () -> Bool
    /// Whether the bars take every press over the page, while a flyout of
    /// theirs stands over it: asked at each hit.
    var barsTakePage: @MainActor () -> Bool = { false }
    /// Which side has a list out over the page, which stands over the bars
    /// and takes every press over the page until it goes.
    var sideFlyouts: BrowserShellStageSideFlyouts?
    /// What a customized layout takes from the page besides the sidebar.
    var insets = BrowserShellStageInsets.none
    /// Whether the sidebar's card carries the window's buttons, which a
    /// customized layout can stand elsewhere.
    var carriesWindowControls = true
    /// The layout the chrome is drawn from. A new one, as a setting, a preset
    /// or a reset gives, fades the bars and the sides into their new places
    /// while the page glides to its new edges.
    var layout: DeviceLayout?
    @ViewBuilder let page: Page
    @ViewBuilder let sidebar: Sidebar
    /// The window's bar along the top of the page, over the page and the
    /// sidebar, given the page's area in its own coordinates.
    let pageBar: (Anchor<CGRect>?) -> PageBar
    /// The side across the window from the sidebar, as wide as `insets`
    /// says.
    @ViewBuilder let secondary: Secondary
    /// What lies over everything the stage shows, as a selection on its way
    /// from one part of the window to another does. It takes no press.
    @ViewBuilder let over: Over

    // MARK: - Actions - Hosting

    func makeNSView(context: Context) -> Stage {
        Stage(
            page: page, sidebar: sidebar, pageBar: pageBar, secondary: secondary, over: over, edge: placement.edge)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Stage, context: Context) -> CGSize? {
        // The shell gives the stage the window; nothing inside it is measured.
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }

    func updateNSView(_ view: Stage, context: Context) {
        let transaction = context.transaction
        let animates = transaction.animation != nil && !transaction.disablesAnimations
        view.windowControls = windowControls
        view.isInert = isInert
        view.editsTopAddress = editsTopAddress
        view.barsTakePage = barsTakePage
        view.sideFlyouts = sideFlyouts
        // A new layout fades the chrome into its places and moves the page to
        // its new edges, as does what changes along with it.
        let takesLayout = view.takeLayout(layout, placement: placement, animated: animates && motion != nil)
        let moves = animates || takesLayout ? motion : nil
        view.set(insets: insets, along: moves?.docking)
        view.carriesWindowControls = carriesWindowControls
        view.show(page: page, sidebar: sidebar, pageBar: pageBar, secondary: secondary, over: over)
        view.place(placement, direction: context.environment.layoutDirection, motion: moves)
    }
}
