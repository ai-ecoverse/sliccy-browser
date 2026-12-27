import SwiftUI

/// A More menu's row for a way between Spaces: a submenu of every Space the
/// window offers, each switching to it.
struct BrowserLayoutSpacesMenu: View {
    // MARK: - Variables

    let folded: BrowserLayoutFoldedPiece

    // MARK: - Actions - Presentation

    var body: some View {
        let sidebar = folded.context.sidebar
        Menu {
            Group {
                ForEach(sidebar.availableSpaces) { space in
                    Button {
                        sidebar.selectSpace(space.id)
                    } label: {
                        BrowserSpaceIdentityLabel(space: space, title: space.settings.name)
                    }
                }
            }
            .crestMenuActionLabelStyle()
        } label: {
            Label(folded.title, systemImage: folded.part.symbol)
        }
    }
}
