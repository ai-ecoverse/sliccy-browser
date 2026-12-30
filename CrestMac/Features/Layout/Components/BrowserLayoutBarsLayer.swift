import SwiftUI

/// The bars of a customized layout along the page's top and bottom, between
/// the sides, laid over the page's column.
struct BrowserLayoutBarsLayer: View {
    // MARK: - Types

    /// How wide the sides stand at the window's leading and trailing ends.
    struct Ends: Equatable {
        static let none = Ends(leadingSide: 0, trailingSide: 0, leadingCorner: 0, trailingCorner: 0)

        /// How far the page stands in from each end, which a bar that runs
        /// only over the page leaves free where the other bar reaches over
        /// the side.
        let leadingSide: CGFloat
        let trailingSide: CGFloat
        /// How wide a corner of its own is at each end: its side's width,
        /// whether or not the side shows.
        let leadingCorner: CGFloat
        let trailingCorner: CGFloat
    }

    // MARK: - Variables

    let plan: BrowserLayoutPlan
    let context: BrowserLayoutPieceContext
    var ends = Ends.none
    /// The sidebar's columns, which the bars carry across the page.
    var grid = BrowserLayoutGrid.standard

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The window's own scheme, which its ground is drawn in: the bars take
    /// the shown Space's.
    @Environment(\.colorScheme) private var windowScheme

    // MARK: - Actions - Presentation

    var body: some View {
        VStack(spacing: 0) {
            if let top = plan.top {
                bar(top)
            }
            Spacer(minLength: 0)
                .allowsHitTesting(false)
            if let bottom = plan.bottom {
                bar(bottom)
            }
        }
        // The pointer brings a hiding bar out from anywhere over the page.
        .background {
            ZStack {
                ForEach([plan.top, plan.bottom].compactMap { $0 }.filter(\.hides), id: \.region.edge.tag) { bar in
                    BrowserLayoutEdgeReach(
                        reveal: context.model.chrome.reveal(along: bar.region.edge), edge: bar.region.edge)
                }
            }
        }
        .modifier(
            SpacePagerColorScheme(spaces: context.sidebar.availableSpaces, shown: context.model.browser.shownSpace)
        )
        .modifier(
            SpaceForegroundBlend(
                spaces: context.sidebar.availableSpaces, selectedSpaceID: context.model.browser.selectedSpaceID)
        )
        .environment(\.guardsTitleBarInput, true)
        .environment(\.browserLayoutGrid, grid)
    }

    private func bar(_ bar: BrowserLayoutPlan.Bar) -> some View {
        HStack(spacing: 0) {
            gap(of: bar, at: .leading)
            band(bar)
            gap(of: bar, at: .trailing)
        }
        .overlay(alignment: .topLeading) {
            if !bar.lead.isEmpty {
                BrowserLayoutBarLead(bar: bar, context: context)
            }
        }
        // The room left over a side would otherwise take every height
        // offered, and the bar would stand in the middle of the window.
        .frame(height: bar.height)
        .environment(\.browserLayoutEdge, bar.region.edge)
    }

    /// The bar with the corners of their own at its ends, on one surface.
    /// One that goes with the sidebar, or for the page only, slides off
    /// its edge as the page takes its room, and back.
    private func band(_ bar: BrowserLayoutPlan.Bar) -> some View {
        ZStack {
            if bar.hides {
                BrowserLayoutHidingBar(bar: bar, context: context, ground: ground(of: bar))
            } else {
                HStack(spacing: 0) {
                    corner(of: bar, at: .leading)
                    BrowserLayoutBarView(bar: bar, context: context)
                    corner(of: bar, at: .trailing)
                }
                .frame(height: bar.height)
                .background { BrowserWindowTitleBarSurface() }
                .transition(.move(edge: bar.region.edge.edge).combined(with: .opacity))
            }
        }
        .animation(CrestMotion.chrome.unlessReducingMotion(reduceMotion), value: bar.hides)
    }

    /// What a hiding bar draws the window's ground by, where it grows the
    /// window's border over the page.
    private func ground(of bar: BrowserLayoutPlan.Bar) -> BrowserLayoutGrownBorder.Ground {
        BrowserLayoutGrownBorder.Ground(
            scheme: windowScheme,
            leadingSide: plan.reach(of: bar, toward: .leading) == nil ? 0 : ends.leadingSide,
            trailingSide: plan.reach(of: bar, toward: .trailing) == nil ? 0 : ends.trailingSide)
    }

    /// The room over the side at `end` that a bar running only over the
    /// page leaves free, where the other bar reaches over that side or the
    /// window's corner holds pieces at the top bar's start, which the top
    /// bar's own pieces stand past.
    @ViewBuilder private func gap(of bar: BrowserLayoutPlan.Bar, at end: HorizontalEdge) -> some View {
        if plan.barsReach(toward: end), plan.reach(of: bar, toward: end) == nil {
            if end == .leading {
                let lead = bar.lead.isEmpty ? 0 : bar.leadWidth - BrowserLayoutGrid.inset
                BrowserLayoutBarLeadingRoom(standing: max(ends.leadingSide, lead), pastLead: !bar.lead.isEmpty)
            } else {
                Color.clear
                    .frame(width: ends.trailingSide)
                    .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder private func corner(of bar: BrowserLayoutPlan.Bar, at end: HorizontalEdge) -> some View {
        if let corner = plan.reach(of: bar, toward: end), corner.owner.holdsPieces {
            BrowserLayoutCornerView(corner: corner, bar: bar, context: context)
                .frame(width: end == .leading ? ends.leadingCorner : ends.trailingCorner)
        }
    }
}
