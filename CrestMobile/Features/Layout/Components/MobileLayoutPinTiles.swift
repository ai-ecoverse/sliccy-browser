import SwiftUI

/// The shown Space's pinned tabs as the sidebar's tiles, for a side without
/// the open tabs. The editor keeps a place for them while a Space has none, or
/// as many as a person made room for.
struct MobileLayoutPinTiles: View {
    // MARK: - Variables

    let piece: LayoutPiece
    let context: MobileLayoutPieceContext

    var body: some View {
        if let space = context.shownSpace, !context.spaceAccess.isLocked(space), let list = context.list(of: space) {
            let rows = context.sizing(of: piece)?.tileRows
            Group {
                if space.shownPins.isEmpty, context.isArranging, rows == nil {
                    MobileLayoutStandIn(piece: piece)
                } else {
                    BrowserPinnedTabsDropSection(context: list)
                        .equatable()
                        .environment(
                            \.browserPinnedTabArrangement,
                            BrowserPinnedTabArrangement(holds: rows, showsPlaces: context.isArranging))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
