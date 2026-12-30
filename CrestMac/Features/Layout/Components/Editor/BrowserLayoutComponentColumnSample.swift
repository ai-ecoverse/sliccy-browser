import SwiftUI

/// A component as a piece of it starts down a sidebar, laid out at the
/// size it stands there and scaled down whole to fit `room`, so it shows
/// complete however small its room.
struct BrowserLayoutComponentColumnSample: View {
    // MARK: - Variables

    let kind: LayoutPieceKind
    /// How large the piece stands down the sidebar.
    let size: CGSize
    let room: CGSize
    let pieces: BrowserLayoutPieceContext

    private var scale: CGFloat {
        min(1, room.width / max(size.width, 1), room.height / max(size.height, 1))
    }

    /// How large the piece shows in the room.
    var fitted: CGSize {
        CGSize(width: size.width * scale, height: size.height * scale)
    }

    // MARK: - Actions - Presentation

    var body: some View {
        BrowserLayoutPieceView(
            piece: BrowserLayoutComponentSamples.columnPiece(of: kind), form: .column, context: pieces.lifted
        )
        .environment(\.browserLayoutIsPicture, true)
        .environment(\.browserLayoutGrid, .standard)
        .frame(width: size.width, height: size.height)
        .scaleEffect(scale)
        .frame(width: fitted.width, height: fitted.height)
    }
}
