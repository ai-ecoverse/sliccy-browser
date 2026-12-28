import SwiftUI

/// The shown Space's pinned tabs as a list inside a More menu.
struct MobileLayoutPinsMenu: View {
    // MARK: - Variables

    let name: MobileLayoutPieceSummary
    let context: MobileLayoutPieceContext

    var body: some View {
        if let space = context.shownSpace, !context.spaceAccess.isLocked(space), let list = context.list(of: space),
            !space.shownPins.isEmpty
        {
            Menu {
                ForEach(space.shownPins) { MobileLayoutTabMenuRow(tab: $0, list: list, context: context) }
            } label: {
                Label {
                    Text(name.title)
                } icon: {
                    Image(systemName: name.symbol)
                }
            }
        }
    }
}
