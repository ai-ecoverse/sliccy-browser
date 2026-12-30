import SwiftUI

/// A bar that hides until the pointer reaches its edge of the window. The top
/// one comes down as the window's own border grows over the page
/// (``BrowserLayoutGrowingBar``), and the bottom one slides in over it
/// (``BrowserLayoutHidingSurface``). A site's request brings it out too, as it
/// may hold where the site asks, and keeps it until it is answered, as the
/// command palette open at its address field does.
struct BrowserLayoutHidingBar: View {
    // MARK: - Variables

    let bar: BrowserLayoutPlan.Bar
    let context: BrowserLayoutPieceContext
    let ground: BrowserLayoutGrownBorder.Ground

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var reveal: BrowserLayoutEdgeReveal { context.model.chrome.reveal(along: bar.region.edge) }

    /// Whether a site's request waits on the window's chrome, not on its own
    /// page, or the command palette stands at the bar's address field.
    private var isNeeded: Bool {
        !context.plan.pagesAskForThemselves && context.model.pages.pendingPermissionRequestID != nil
            || context.model.chrome.holdsPalette(along: bar.region.edge)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        surface
            .onChange(of: isNeeded, initial: true) { _, isNeeded in reveal.need(isNeeded) }
    }

    @ViewBuilder private var surface: some View {
        let pieces = BrowserLayoutBarView(bar: bar, context: context).frame(height: bar.height)
        let depth = bar.height + reveal.clearance
        if bar.region.edge == .top {
            pieces
                .frame(height: depth, alignment: .bottom)
                .background { BrowserWindowTitleBarSurface() }
                .modifier(BrowserLayoutRevealHold(reveal: reveal, edge: bar.region.edge))
                .modifier(
                    BrowserLayoutGrowingBar(
                        share: reveal.isRevealed ? 1 : 0, depth: depth, model: context.model, ground: ground,
                        windowControls: bar.holdsWindowButtons ? context.windowControls : nil)
                )
                .animation(CrestMotion.chrome.unlessReducingMotion(reduceMotion), value: reveal.isRevealed)
                .animation(CrestMotion.chrome.unlessReducingMotion(reduceMotion), value: reveal.clearance)
                // The room over it in full screen reaches down over the page.
                .frame(height: bar.height, alignment: .top)
        } else {
            pieces
                .modifier(
                    BrowserLayoutHidingSurface(
                        reveal: reveal, edge: bar.region.edge, depth: bar.height,
                        space: context.model.browser.shownSpace, spaces: context.sidebar.availableSpaces)
                )
                // A bar that holds the window's buttons takes them along while
                // it hides, and they show again with it.
                .onChange(of: reveal.isRevealed, initial: true) { _, isRevealed in
                    if bar.holdsWindowButtons { context.windowControls.tuck(!isRevealed) }
                }
                .onDisappear { context.windowControls.tuck(false) }
        }
    }
}
