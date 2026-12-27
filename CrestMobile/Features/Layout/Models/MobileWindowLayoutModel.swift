import Foundation
import Observation

/// One wide window's layout as this device keeps it: where everything in the
/// window stands, what its editor offers, and the changes a person makes to
/// it. Making one does nothing by itself, since SwiftUI makes models it never
/// keeps.
@Observable
@MainActor
final class MobileWindowLayoutModel {
    // MARK: - Types

    /// Where everything of a layout stood, kept until what it was asked for
    /// changes.
    private struct Standing {
        let layout: DeviceLayout
        let facts: TouchWindowFacts
        let cardsHalf: MobileCardsHalf?
        let placement: TouchWindowPlacement?
    }

    // MARK: - Variables

    let editing: MobileLayoutEditorSession
    @ObservationIgnored private var standing: Standing?
    @ObservationIgnored private let core: CrestCore

    /// The layout to draw: the one its editor shows, or the device's own.
    /// Nil until the core has said.
    var layout: DeviceLayout? { editing.rendered ?? core.state.deviceLayout }

    /// Whether the window draws its layout: once a person has changed it, or
    /// while they do. An untouched one is Crest's own sidebar beside the page.
    var isArranged: Bool { editing.isActive || layout?.isCustomized == true }

    /// Where everything stands in the window now, as it was last asked, or
    /// nil while it draws no layout, or none of its own over a fold.
    var current: TouchWindowPlacement? { isArranged ? standing?.placement : nil }

    var history: LayoutHistory { core.state.deviceLayoutHistory }

    /// Every starting layout as this device would wear it, and which the
    /// device's own already is. One that brings a look of the open tabs is
    /// told by that look too, so another look offers them anew.
    var presets: [TouchLayoutPresetOffer] {
        _ = (core.state.deviceLayout, core.state.deviceAppearance)
        return (try? core.query(OfferTouchLayoutPresets()))?.presets ?? []
    }

    /// The pieces the device's own layout can still take. One being carried
    /// in stays among them until it is dropped, so its tile outlives the drag
    /// that began on it.
    var tray: [TouchLayoutPiece] {
        guard let layout = core.state.deviceLayout else { return [] }
        return (try? core.query(OfferTouchPieces(layout: layout)))?.pieces ?? []
    }

    // MARK: - Initializers

    init(core: CrestCore) {
        self.core = core
        editing = MobileLayoutEditorSession(core: core)
    }

    // MARK: - Actions - Drawing

    /// Where everything stands in a window that `facts` describe. While a fold
    /// gives the open tabs `cardsHalf`, that is the Sidebar arrangement with
    /// the person's own column beside it, whatever they laid out, and nil where
    /// the cards stand below the page, under a row of controls of their own.
    func placement(_ facts: TouchWindowFacts, cardsHalf: MobileCardsHalf? = nil) -> TouchWindowPlacement? {
        editing.window = facts
        guard let layout else { return nil }
        if let standing, standing.layout == layout, standing.facts == facts, standing.cardsHalf == cardsHalf {
            return standing.placement
        }
        let placement = cardsHalf?.standsBelowPage == true ? nil : place(layout, facts, isBesideCards: cardsHalf != nil)
        standing = Standing(layout: layout, facts: facts, cardsHalf: cardsHalf, placement: placement)
        editing.columnEdge = placement?.column?.edge
        return placement
    }

    private func place(
        _ layout: DeviceLayout, _ facts: TouchWindowFacts, isBesideCards: Bool
    ) -> TouchWindowPlacement? {
        let own = try? core.query(PlaceTouchWindow(layout: layout, facts: facts))
        guard isBesideCards, let own, let sidebar = presets.first(where: { $0.preset == .sidebar })?.layout,
            let cards = try? core.query(PlaceTouchWindow(layout: sidebar, facts: facts))
        else { return own }
        return TouchWindowPlacement(
            sidebar: cards.sidebar, otherSide: nil, top: nil, bottom: nil, column: own.column,
            showsAddress: cards.showsAddress, libraryStandsAlone: cards.libraryStandsAlone,
            sizings: cards.sizings)
    }

    // MARK: - Actions - Editing

    /// Makes `edit` to the device's layout. False when it was refused, which
    /// the editor shows.
    @discardableResult
    func change(_ edit: LayoutEdit) -> Bool {
        editing.change(edit)
    }

    /// Lays the window out as `preset`, with the look of the open tabs it
    /// brings.
    func apply(_ preset: TouchLayoutPreset) {
        editing.send { ApplyTouchLayoutPreset(preset: preset, expectedRevision: $0) }
    }

    /// Gives the open tabs, the pinned tabs and what plays `look`, which Undo
    /// takes back as it does any other change.
    func choose(_ look: LayoutLook) {
        editing.send { ChooseLayoutLook(look: look, expectedRevision: $0) }
    }

    func undo() {
        editing.send { UndoLayoutChange(expectedRevision: $0) }
    }

    func redo() {
        editing.send { RedoLayoutChange(expectedRevision: $0) }
    }
}
