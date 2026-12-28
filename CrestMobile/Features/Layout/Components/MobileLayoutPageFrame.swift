import SwiftUI

/// The bars and the second side of a wide window's layout round its page. The
/// page keeps its place in the view tree whatever stands round it, so a page
/// never loads again, and never loses its scroll place, for a change of
/// layout.
struct MobileLayoutPageFrame<Page: View>: View {
    // MARK: - Types

    /// What stands round the page, which glides when it changes. The page's
    /// own changes, and a drag of the sidebar's edge, move nothing here.
    private struct Surroundings: Equatable {
        let topRows: Int
        let bottomRows: Int
        let otherEdge: HorizontalEdge?
    }

    // MARK: - Variables

    /// Where everything stands, or nil for a window with nothing round its
    /// page.
    let placement: TouchWindowPlacement?
    /// The edge a docked sidebar takes, or nil while none stands beside the
    /// page.
    let dockedEdge: HorizontalEdge?
    let context: MobileLayoutPieceContext
    @ViewBuilder let page: Page

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement

    var body: some View {
        HStack(spacing: 0) {
            otherSide(at: .leading)
            VStack(spacing: 0) {
                if let top = placement?.top {
                    MobileLayoutBar(bar: top, context: context)
                        .padding(insets(for: .top))
                        .zIndex(1)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                page
                    // What a page would rather have never pushes the bars off
                    // the window.
                    .frame(minHeight: 0, maxHeight: .infinity)
                    // The editor lies over it.
                    .modifier(MobileCoveredContent(isCovered: context.isArranging))
                    .padding(.top, placement?.top == nil ? 0 : -pageOverlap)
                    .padding(.bottom, placement?.bottom == nil ? 0 : -pageOverlap)
                if let bottom = placement?.bottom {
                    MobileLayoutBar(bar: bottom, context: context)
                        .padding(insets(for: .bottom))
                        .zIndex(1)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            otherSide(at: .trailing)
        }
        .animation(CrestMotion.chrome.unlessReducingMotion(reduceMotion), value: surroundings)
    }

    // MARK: - Actions - Drawing

    @ViewBuilder private func otherSide(at edge: HorizontalEdge) -> some View {
        if let side = placement?.otherSide, otherEdge == edge {
            MobileLayoutOtherSide(side: side, context: context)
                .transition(.move(edge: edge == .leading ? .leading : .trailing).combined(with: .opacity))
        }
    }

    // MARK: - Actions - Reading

    private var surroundings: Surroundings {
        Surroundings(
            topRows: placement?.top?.rows.count ?? 0, bottomRows: placement?.bottom?.rows.count ?? 0,
            otherEdge: otherEdge)
    }

    /// The edge the second side takes, or nil without one.
    private var otherEdge: HorizontalEdge? {
        placement?.otherSide.map {
            BrowserChromeAppearance.sidebarEdge(onRight: $0.edge == .trailing, in: layoutDirection)
        }
    }

    /// Whether the page's column starts in the display's own round corners,
    /// beside the system's column on iPhone Duo.
    private var startsInCorners: Bool {
        controlPlacement.runsDownSide && dockedEdge != .leading && otherEdge != .leading
    }

    /// How far the page reaches under a bar. A framed page in the display's
    /// round corners stands off its top and bottom by the display's margin,
    /// which a bar there has already cleared. A page without a frame has no
    /// margin to give up, and starts where the bar ends.
    private var pageOverlap: CGFloat {
        startsInCorners && !BrowserDeviceAppearanceStore.shared.isBorderless
            ? MobileBrowserRootLayout.displayEdgeMargin - CrestSpacing.medium : 0
    }

    /// The room round a bar: a little beside a side, more at the window's
    /// edge, and more still in the display's round corners, or in either corner
    /// of a visionOS window.
    private func insets(for bar: VerticalEdge) -> EdgeInsets {
        func inset(at edge: HorizontalEdge) -> CGFloat {
            if dockedEdge == edge || otherEdge == edge { return MobileLayoutBar.sideInset }
            if controlPlacement.standsInOrnament { return MobileLayoutBar.cornerInset }
            return edge == .leading && startsInCorners
                ? MobileLayoutBar.cornerInset : MobileLayoutBar.edgeInset
        }
        return EdgeInsets(
            top: bar == .top && (startsInCorners || controlPlacement.standsInOrnament)
                ? MobileLayoutBar.cornerTopInset : 0, leading: inset(at: .leading),
            bottom: bar == .bottom ? MobileLayoutBar.bottomInset : 0, trailing: inset(at: .trailing))
    }
}
