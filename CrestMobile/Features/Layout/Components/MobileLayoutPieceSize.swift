import SwiftUI

/// Stands a piece of a wide window's layout as large as a person sized it, as
/// the core says: across a row as wide as it was given while the row has room,
/// and down a side as tall. One nobody sized stays as large as what it holds.
struct MobileLayoutPieceSize: ViewModifier {
    // MARK: - Variables

    let sizing: TouchPieceSizing?
    let form: MobileLayoutPieceForm

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        switch form {
        case .row, .bar:
            content.frame(minWidth: leastWidth, maxWidth: mostWidth)
        case .line, .rail:
            content.frame(minHeight: height, maxHeight: mostHeight, alignment: .top)
        case .column, .menu:
            content
        }
    }

    // MARK: - Actions - Reading

    private var leastWidth: CGFloat? { sizing?.leastWidth.map { CGFloat($0) } }

    private var mostWidth: CGFloat? {
        sizing?.growsAcross == true ? .infinity : sizing?.width.map { CGFloat($0) }
    }

    private var height: CGFloat? { sizing?.height.map { CGFloat($0) } }

    private var mostHeight: CGFloat? { sizing?.growsDown == true ? .infinity : height }
}
