import SwiftUI

/// Draws the insertion line for a run that has no rows of its own to anchor one
/// on: an unfiled saved list under a folder that holds every saved tab, a
/// pinned grid nobody has filled, a current list that was just cleared.
///
/// A populated run leaves the line to `BrowserSidebarReorderSourceModifier`, so
/// it travels with the row beside the gap. An empty run has no such row and
/// would otherwise show nothing at all while still accepting the drop — the
/// drag reads as refused right up until it lands somewhere.
///
/// Apply this to the run itself, not to the section's whole drop zone: the
/// unfiled saved rows sit *below* the folder groups in the same zone, and the
/// current tabs sit below the new-tab row, so only the run knows where its
/// first row would appear.
struct BrowserSidebarReorderSectionIndicatorModifier: ViewModifier {
    let section: BrowserSidebarReorderSection
    let state: BrowserSidebarReorderState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sidebarSpacePresentation) private var presentation

    /// The Space whose page draws the run: the page's own, or the lift's in
    /// a shell without retained pages.
    private var space: BrowserSpaceRuntimeAssignment? {
        presentation?.assignment ?? state.lift?.item.spaceAssignment
    }

    private var indicator: BrowserSidebarReorderIndicator? {
        guard !state.picture.isLayoutActive, !section.usesGridOrdering, let space else { return nil }
        return state.picture.emptySectionIndicator(for: section, in: space)
    }

    private var emptySpace: CGFloat {
        guard state.picture.isLayoutActive, let space else { return 0 }
        let slot = state.picture.sectionGapSlot(for: section, in: space)
        return slot.anchor == .emptySection ? slot.gapHeight : 0
    }

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            content
            BrowserSidebarReorderGap(height: emptySpace)
        }
        .animation(
            CrestMotion.dragSource.unlessReducingMotion(reduceMotion),
            value: emptySpace
        )
        .overlay(alignment: alignment) {
            if let indicator {
                BrowserSidebarReorderIndicatorLine(indicator: indicator)
            }
        }
        .animation(
            CrestMotion.dragSource.unlessReducingMotion(reduceMotion),
            value: indicator
        )
    }

    /// An empty run inserts at index zero, so the line stands where its first
    /// row would: the top of a list, the leading edge of a grid.
    private var alignment: Alignment {
        section.flowsHorizontally ? .leading : .top
    }
}

/// Gives a vertical destination section real layout capacity for a row arriving
/// from another section. Its candidate rows still use presentation offsets to
/// open the insertion gap; this padding is what keeps those offset rows inside
/// the section's measured frame instead of painting over the section below it.
struct BrowserSidebarReorderSectionReservationModifier: ViewModifier {
    let section: BrowserSidebarReorderSection
    let state: BrowserSidebarReorderState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.sidebarSpacePresentation) private var presentation

    private var height: CGFloat {
        guard let space = presentation?.assignment ?? state.lift?.item.spaceAssignment else { return 0 }
        return state.picture.incomingLiftReservationHeight(for: section, in: space)
    }

    func body(content: Content) -> some View {
        content
            .padding(.bottom, height)
            .animation(
                CrestMotion.dragSource.unlessReducingMotion(reduceMotion),
                value: height
            )
    }
}
