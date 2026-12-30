import SwiftUI

/// A button of the system's own column while its window is being arranged: a
/// menu that moves it or takes it out, since the system draws the column and
/// nothing can be carried out of it.
struct MobileLayoutColumnMenu: View {
    // MARK: - Variables

    let piece: LayoutPiece
    let session: MobileLayoutEditorSession

    @Environment(\.layoutDirection) private var direction
    @Environment(\.mobileBrowserControlPlacement) private var controlPlacement

    // MARK: - Actions - Drawing

    var body: some View {
        if controlPlacement.standsInOrnament {
            // The ornament lies outside the window, so no place in it is one
            // the editor could tell a touch by.
            menu
        } else {
            menu.modifier(MobileLayoutPieceFrame(piece: piece.id, session: session))
        }
    }

    private var menu: some View {
        let summary = MobileLayoutPieceSummary(piece)
        let steps = session.steps(of: piece.id, joinsRows: false, direction: direction)
        return Menu {
            Group {
                Section {
                    ForEach(steps.indices, id: \.self) { index in
                        Button(steps[index].title, systemImage: steps[index].symbol) {
                            session.take(steps[index], with: piece.id)
                        }
                    }
                }
                Section {
                    Button("Remove", systemImage: "minus.circle", role: .destructive) { session.remove(piece.id) }
                }
            }
            .crestMenuActionLabelStyle()
        } label: {
            Label {
                Text(summary.title)
            } icon: {
                Image(systemName: summary.symbol)
            }
        }
    }
}
