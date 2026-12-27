import SwiftUI

/// One way the picked piece can be drawn, and what choosing it does.
@MainActor
struct MobileLayoutPieceChoice {
    // MARK: - Types

    /// The ways each piece can be drawn that the core has no setting for.
    /// Most have none. A look the device keeps shows only down a wide side, so
    /// only a piece there offers it.
    private struct Offer: LayoutPieceRoleVisitor {
        let piece: LayoutPiece
        let standsDownWideSide: Bool
        let model: MobileWindowLayoutModel
        let look: LayoutLook

        func tabList() -> [MobileLayoutPieceChoice] {
            guard standsDownWideSide else { return [] }
            return OpenTabsLook.all.map { tabs in
                choice(tabs.title, isChosen: look.openTabs == tabs) { $0.openTabs = tabs }
            }
        }

        func spaceSwitcher() -> [MobileLayoutPieceChoice] {
            [choice("Every Space", as: .spaceSwitcher), choice("One Button", as: .spaceSelector)]
        }

        func spaceSelector() -> [MobileLayoutPieceChoice] { spaceSwitcher() }
        func pinnedTiles() -> [MobileLayoutPieceChoice] { [] }
        func pinnedCells() -> [MobileLayoutPieceChoice] { [] }
        func widgetDeck() -> [MobileLayoutPieceChoice] { [] }
        func windowControls() -> [MobileLayoutPieceChoice] { [] }
        func command() -> [MobileLayoutPieceChoice] { [] }
        func addressField() -> [MobileLayoutPieceChoice] { [] }
        func emptyRoom() -> [MobileLayoutPieceChoice] { [] }

        /// A look the device gives every window.
        private func choice(
            _ title: LocalizedStringResource, isChosen: Bool, _ change: @escaping (inout LayoutLook) -> Void
        ) -> MobileLayoutPieceChoice {
            MobileLayoutPieceChoice(title: title, isChosen: isChosen) {
                var look = look
                change(&look)
                CrestMotion.perform(.dragReorder) { model.choose(look) }
            }
        }

        /// The piece as another kind that does the same.
        private func choice(_ title: LocalizedStringResource, as kind: LayoutPieceKind) -> MobileLayoutPieceChoice {
            MobileLayoutPieceChoice(title: title, isChosen: piece.kind == kind) {
                model.editing.replace(piece.id, with: kind)
            }
        }
    }

    // MARK: - Variables

    let title: LocalizedStringResource
    let isChosen: Bool
    let choose: () -> Void

    // MARK: - Actions - Offering

    static func all(
        for place: MobileLayoutMap.Place, model: MobileWindowLayoutModel, appearance: DeviceAppearance
    ) -> [MobileLayoutPieceChoice] {
        let isRail = model.editing.map?.isRail(place.edge) == true
        let look = LayoutLook(
            openTabs: appearance.openTabsLook, pins: appearance.pinLayout,
            widgets: appearance.widgetLook ?? DevicePlatform.current.standardWidgetLook)
        return place.piece.kind.role.visit(
            with: Offer(
                piece: place.piece, standsDownWideSide: place.edge.isSide && !isRail, model: model, look: look))
    }
}
