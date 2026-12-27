import SwiftUI

/// A button's own plate grown into its list, drawn over the region that
/// holds the button: the Space Selector's Spaces, or the Extensions button's
/// extensions.
///
/// The core places it (``LayoutPlateListPlacement``). Its header stands over
/// the button's own row, which stays put as the plate grows round it, or
/// there is none where the list drops from the button. The rows come in
/// after the plate, and fade before it folds back.
struct BrowserLayoutGrownPlate<Header: View, Rows: View>: View {
    // MARK: - Variables

    let presentation: BrowserLayoutPlatePresentation
    let region: BrowserLayoutListRegion
    let list: LayoutPlateListPlacement
    let browser: BrowserStore
    @ViewBuilder let header: Header
    /// The rows, which come in and fade as they are told whether they show.
    @ViewBuilder let rows: (Bool) -> Rows

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isGrown = false
    @State private var showsRows = false

    // MARK: - Actions - Presentation

    var body: some View {
        let open = list.frame.rect
        let frame = isGrown || reduceMotion ? open : region.control
        plate
            // The rows keep their places as the plate uncovers them.
            .offset(x: open.minX - frame.minX, y: list.growsUp ? open.maxY - frame.maxY : open.minY - frame.minY)
            .frame(width: frame.width, height: frame.height, alignment: list.growsUp ? .bottomLeading : .topLeading)
            .clipShape(BrowserLayoutSpaceSelector.fieldShape)
            .modifier(BrowserLayoutPlateSurface(isGrown: isGrown))
            .opacity(reduceMotion && !isGrown ? 0 : 1)
            .position(x: frame.midX, y: frame.midY)
            .frame(width: region.size.width, height: region.size.height, alignment: .topLeading)
            .animation(reduceMotion ? CrestMotion.reducedMotionFade : CrestMotion.plateMorph, value: isGrown)
            .onChange(of: open, initial: true) { _, open in
                presentation.plateFrame = region.inWindow(open)
            }
            .onAppear { take(presentation.phase) }
            .onChange(of: presentation.phase) { _, phase in take(phase) }
            // A list is the shown Space's, or picks it, so another Space
            // shown from elsewhere closes it.
            .onChange(of: browser.selectedSpaceID) { if presentation.isOpen { presentation.close() } }
    }

    /// The header, the hairline and the rows, laid out at the list's full
    /// size, so the plate uncovers them as it grows.
    private var plate: some View {
        VStack(spacing: 0) {
            if !list.growsUp { heading }
            ScrollView(.vertical) { rows(showsRows) }
                .scrollIndicators(.never)
                .scrollDisabled(list.rowsHeight >= list.contentHeight)
                .frame(height: list.rowsHeight)
            if list.growsUp { heading }
        }
        .frame(width: list.frame.width, height: list.frame.height)
    }

    @ViewBuilder private var heading: some View {
        if !list.drops {
            if list.growsUp { hairline }
            header.frame(width: list.frame.width, height: list.headerHeight, alignment: .leading)
            if !list.growsUp { hairline }
        }
    }

    private var hairline: some View {
        Divider().frame(height: list.hairline)
    }

    // MARK: - Actions - Showing

    private func take(_ phase: BrowserLayoutPlatePresentation.Phase) {
        isGrown = phase.isGrown
        showsRows = phase.showsRows
    }
}
