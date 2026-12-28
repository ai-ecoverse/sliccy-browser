import SwiftUI

/// One entry of the open tabs across a bar, at the width the strip's fit
/// gives it: a tab's chip; a folder's heading on a band of its colour, which
/// its tabs follow on the band, all of them while it stands open and those it
/// keeps while it is closed, a folder inside on its own band; or a split's
/// outline. A hairline stands between two resting
/// tabs. Each is a row of the window's shared carry: while a lift
/// passes or leaves the strip, the chips step aside as the core places them
/// and a band reaches over the room they make; a chip the lift aims at the
/// middle of opens its parts, and a closed folder it lands inside wears the
/// sidebar's outline.
struct BrowserLayoutStripEntry: View {
    // MARK: - Variables

    let model: BrowserRootModel
    let space: SpaceModel
    let item: BrowserLayoutStripItem
    let fit: LayoutStripFit
    /// The row before this one in its list or band, if any.
    let previous: SidebarRow?
    /// Whether a folder holding this entry is carried whole, so its chips
    /// wear none of the strip's selection.
    let isInsideCarried: Bool
    let hover: BrowserLayoutStripHover
    let willClose: () -> Void

    @Environment(\.browserLayoutStripHolder) private var holder
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The row the carry knows this entry as.
    private var itemID: BrowserSidebarReorderItemID { BrowserLayoutStripHolder.itemID(of: item.row) }

    /// Whether this entry is carried, or waits for the lift landing on it.
    private var hides: Bool { holder?.hides(itemID) ?? false }

    /// Whether the strip glides the selection to this entry's chips: all but
    /// a carried one's.
    private var glidesSelection: Bool { !isInsideCarried && !hides }

    // MARK: - Actions - Presentation

    var body: some View {
        Group {
            if item.row.kind == .folder {
                folder
            } else if item.row.kind == .split {
                BrowserLayoutSplitChip(
                    model: model, space: space, row: item.row, isRail: false, glidesSelection: glidesSelection,
                    fit: fit, willClose: willClose
                )
                .overlay { parts }
                .modifier(BrowserLayoutStripRow.chip(item.row))
                .modifier(BrowserLayoutStripStep(item.row))
            } else {
                BrowserLayoutTabChip(
                    model: model, space: space, row: item.row, isRail: false, glidesSelection: glidesSelection,
                    showsTitle: fit.showsTitles, item: item, willClose: willClose
                )
                .frame(width: fit.share)
                .onHover { hover.pointer(isOver: $0, chip: item.row.id) }
                .overlay(alignment: .leading) {
                    // One stands between two tabs while none moves for a lift.
                    if holder?.state.isDragging != true, let previous, previous.kind == .tab {
                        BrowserLayoutStripSeam(hover: hover, tabs: [previous, item.row], space: space, model: model)
                            .offset(x: -BrowserLayoutPlan.gutter)
                    }
                }
                .overlay { parts }
                .modifier(BrowserLayoutStripRow.chip(item.row))
                .modifier(BrowserLayoutStripStep(item.row))
            }
        }
        // An entry that shows the parts of a chip the lift aims at draws
        // over its neighbours.
        .zIndex(showsParts ? 1 : 0)
    }

    /// The parts of this chip while a lift aims at its middle, laid across
    /// it as wide as the core reaches them.
    private var parts: some View {
        ZStack {
            if let highlight = holder?.parts(of: itemID) {
                // The bubble under the carried favicon names the lit part.
                BrowserSidebarTabDropParts(
                    highlight: highlight, cornerRadius: BrowserLayoutPlan.chipRadius,
                    glide: CrestMotion.selectionGlide.unlessReducingMotion(reduceMotion), namesLitPart: false
                )
                .frame(minWidth: CGFloat(DesignLayout.sidebarDropPartsReach), maxWidth: .infinity)
                .frame(height: BrowserLayoutGrid.plateHeight)
                .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
            }
        }
        .animation(CrestMotion.selection.unlessReducingMotion(reduceMotion), value: holder?.parts(of: itemID)?.rowID)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Whether this entry is, or holds on its band, the chip whose parts the
    /// lift lights.
    private var showsParts: Bool {
        guard let rowID = holder?.state.picture.tabDropHighlight?.rowID.rowID else { return false }
        return item.holds(rowID)
    }

    /// The folder's heading on its band, and the tabs it shows after it,
    /// each growing in from 80% as it comes.
    private var folder: some View {
        let headingWidth = fit.headingWidth(of: item.id)
        let folder = space.folders.model(item.row.id)
        let kind = folder?.kind ?? .folder
        return HStack(spacing: BrowserLayoutPlan.gutter) {
            BrowserLayoutTabChip(
                model: model, space: space, row: item.row, isRail: false, glidesSelection: glidesSelection,
                showsTitle: fit.showsTitles, item: item, willClose: willClose
            )
            .frame(width: headingWidth)
            // A closed folder takes a lift inside it, wearing the sidebar's
            // drop outline while it would.
            .modifier(item.isOpen ? .nowhere : BrowserLayoutStripZone.folder(item.id))
            .modifier(BrowserLayoutStripRow.heading(item.row))
            .modifier(BrowserLayoutStripStep(item.row))
            ForEach(Array(item.items.enumerated()), id: \.element.id) { index, inside in
                BrowserLayoutStripEntry(
                    model: model, space: space, item: inside, fit: fit,
                    previous: index > 0 ? item.items[index - 1].row : nil,
                    isInsideCarried: isInsideCarried || hides, hover: hover, willClose: willClose
                )
                .transition(.scale(scale: CrestMotion.entranceScale).combined(with: .opacity))
            }
        }
        .padding(.horizontal, item.leadsBand ? CGFloat(fit.bandInset) : 0)
        // Past the leading half of its heading, or all of a closed folder's,
        // which takes a lift inside it, a lift over the band lands among
        // what it shows.
        .modifier(
            item.leadsBand
                ? BrowserLayoutStripZone.band(
                    of: item.id, leadingInset: CGFloat(fit.bandInset) + headingWidth / (item.isOpen ? 2 : 1))
                : .nowhere
        )
        // The band keeps to the chips' height, as every piece keeps to its
        // row, and reaches past them only at its ends, so it wears their
        // corners.
        .modifier(
            BrowserFolderHighlightSurface(
                color: folder?.displayColor ?? .folderDefault,
                intensity: space.settings.look.folderColorIntensity,
                textColorMode: space.settings.look.textColorMode,
                showsFill: true,
                showsBorders: BrowserDeviceAppearanceStore.shared[keyPath: kind.showsBorders],
                insetsSurface: false, outset: holder?.reach(ofBand: itemID) ?? EdgeInsets(),
                cornerRadius: BrowserLayoutPlan.chipRadius)
        )
        // Opened inside a closed folder only lasts while that folder stays
        // closed around it.
        .onChange(of: item.isInClosedFolder, initial: true) { _, isInside in
            guard !isInside else { return }
            let visibility = model.sidebarInteraction.collapsedFolderVisibility(
                for: BrowserFolderRuntimeAssignment(folderID: item.id, spaceID: space.id, profileID: space.profileID))
            guard visibility.state.isOpenInClosedFolder else { return }
            visibility.state.closedFolderAroundOpened()
        }
        // The folder, band and all, is the row a lift of it carries.
        .modifier(BrowserLayoutStripRow.band(item.row))
        .animation(CrestMotion.selectionGlide.unlessReducingMotion(reduceMotion), value: item.isOpen)
        .animation(
            CrestMotion.selectionGlide.unlessReducingMotion(reduceMotion), value: item.items.map(\.id)
        )
        .animation(
            CrestMotion.dragReorder.unlessReducingMotion(reduceMotion), value: holder?.reach(ofBand: itemID))
    }
}
