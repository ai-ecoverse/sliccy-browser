import SwiftUI

/// Tells the editor where a view draws a piece, while the window is being
/// arranged. Each view of a piece says so for itself.
struct MobileLayoutPieceFrame: ViewModifier {
    // MARK: - Types

    /// Where a piece is drawn, or nil while nobody arranges the window.
    private struct Place: Equatable {
        let piece: UUID
        let frame: CGRect?
    }

    // MARK: - Variables

    let piece: UUID
    let session: MobileLayoutEditorSession

    @State private var view = UUID()

    // MARK: - Actions - Drawing

    func body(content: Content) -> some View {
        let isActive = session.isActive
        content
            .onGeometryChange(for: Place.self) { [piece] in
                Place(piece: piece, frame: isActive ? $0.frame(in: .global) : nil)
            } action: { before, now in
                // A view can go on with the piece another layout has in its
                // place.
                if before.piece != now.piece { session.measure(nil, of: before.piece, in: view) }
                session.measure(now.frame, of: now.piece, in: view)
            }
            .onDisappear { session.measure(nil, of: piece, in: view) }
    }
}
