import SwiftUI

/// What the core stands a layout by as its editor shows it: the window the
/// editor fills, what it knows of the shown Space's pins and of how its pieces
/// draw, and the core itself.
@MainActor
struct BrowserLayoutEditorFacts {
    // MARK: - Variables

    let core: CrestCore
    let window: WindowFacts
    private let editor: LayoutEditorFacts
    /// The shown Space's pinned tabs as the sidebar lays them out, or nil
    /// while no Space shows.
    private let pins: BrowserPinnedTabReorderLayout?
    /// How many extensions the shown Space has pinned.
    private let extensionPins: Int

    // MARK: - Initializers

    /// The editor of `browser`'s layout in a window `size` large that keeps
    /// `sidebarWidth` for its sidebar, its own buttons centred on `titleLine`
    /// where it shows them, with the shown Space's `extensionPins` pinned.
    init(browser: BrowserStore, size: CGSize, sidebarWidth: CGFloat, titleLine: CGFloat?, extensionPins: Int) {
        let pins = browser.shownSpace.map { space in
            var grid = BrowserPinnedTabReorderLayout(ids: space.shownPins.map { .tab($0.id) })
                .applyingPreferences(width: BrowserChromeLayout.sidebarIdealWidth, touch: false)
            grid.tileSpacing = BrowserSidebarDensity.current.pinSpacing
            return grid
        }
        core = browser.core
        window = WindowFacts(
            width: size.width, height: size.height, sidebarWidth: sidebarWidth, sidebarShown: true,
            sidebarDocked: true, pageOnly: false, columnGap: BrowserLayoutGrid.spacedGap,
            drawing: BrowserLayoutPlan.drawingFacts(spaceCount: browser.availableSpaces.count), isFullScreen: false)
        let gap = pins?.tileSpacing ?? BrowserLayoutPlan.gutter
        // A piece holds every Space's pins, so no size holds fewer than the
        // most any Space has.
        editor = LayoutEditorFacts(
            blockGap: BrowserLayoutPlan.blockGap, titleLine: titleLine.map { Double($0) },
            mostPins: browser.availableSpaces.map(\.shownPins.count).max() ?? 0,
            pinnedPitch: Double((pins?.tileHeight ?? BrowserLayoutPlan.unit) + gap), pinnedGap: Double(gap),
            pinRows: .current,
            heldButton: Double(BrowserSidebarAddressFieldMetrics.securityControlSize),
            heldInset: Double(BrowserSidebarAddressFieldMetrics.pointer.horizontalPadding), grip: .current)
        self.pins = pins
        self.extensionPins = extensionPins
    }

    // MARK: - Actions - Asking

    /// Asks where `layout` stands, the piece `stretch` names as long as it
    /// reaches, while `edge` is dragged and `drag` carries a piece.
    func standing(
        _ layout: DeviceLayout, stretch: BrowserLayoutEditorFrames.Stretch?, edge: BrowserLayoutEdgeDrag?,
        drag: BrowserLayoutEditorSession.Drag?
    ) -> StandLayout {
        let holder = layout.regions.flatMap(\.items).flatMap(BrowserLayoutPlan.pieces)
            .first(where: \.kind.role.standsAsPins)
        return StandLayout(
            layout: layout, facts: window, column: column(holding: holder.map { Int($0.units) }, stretch: stretch),
            editor: editor,
            stretch: edge.map { LayoutStretch(edge: $0.edge, reach: $0.reach, stop: $0.stop.depth) },
            carried: drag?.piece, sidebar: drag?.sidebar)
    }

    /// What the pieces down a side stand by, the pinned tabs in as many rows
    /// as a piece that `holds` them has, or their pins need where they outrun
    /// it.
    func column(holding holds: Int?, stretch: BrowserLayoutEditorFrames.Stretch? = nil) -> LayoutColumnFacts {
        let pinned = pins.map { BrowserPinnedTabArrangement(holds: holds, showsPlaces: true).arranging($0).height }
        return LayoutColumnFacts(
            columnGap: window.columnGap, tabRowPitch: window.drawing.tabRowPitch,
            pinnedHeight: max(BrowserLayoutPlan.unit, pinned ?? 0), tileInset: BrowserLayoutPlan.tileInset,
            widgetsHeight: window.drawing.widgetsHeight, pinCount: pins?.ids.count ?? 0, extensionPins: extensionPins,
            stretchID: stretch?.id, stretchLength: Double(stretch?.length ?? 0), spaceCount: window.drawing.spaceCount)
    }
}
