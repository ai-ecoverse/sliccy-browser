import SwiftUI

/// A finger sizes the picked piece by its grabbers, and shares the room of two
/// that grow beside each other by the line between them, as a pointer does on
/// the Mac.
extension MobileLayoutEditorSession {
    // MARK: - Types

    /// The grabber or the share line a finger holds, and how the pieces stood
    /// when it took it.
    struct Hold {
        // MARK: - Types

        enum Handle {
            /// A grabber of a piece, pressed `offset` past the end of its run.
            case grip(BrowserLayoutEditorGrip, BrowserLayoutPlacement, offset: CGFloat)
            case share(BrowserLayoutEditorShareLine)
        }

        // MARK: - Variables

        let handle: Handle
        /// What it makes of the layout by now.
        var edit: LayoutEdit?
        /// Whether it is dragged past where its piece stops.
        var isAtLimit = false
    }

    // MARK: - Variables

    /// Every piece in the window as it is drawn now.
    var placements: [BrowserLayoutPlacement] {
        // The window's frames are no state of their own, so the picked
        // piece's say when they moved.
        _ = pickedFrames
        guard let layout = rendered ?? core.state.deviceLayout, let window, let facts = editorFacts,
            let standing = try? core.query(StandTouchLayout(layout: layout, facts: window, editor: facts))
        else { return [] }
        let pieces = Dictionary(
            BrowserLayoutEdit.readingOrder(of: layout).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return standing.pieces.filter { !$0.isFolded }.compactMap { standing in
            pieces[standing.id].map { BrowserLayoutPlacement($0, standing: standing) }
        }
    }

    // MARK: - Actions - Sizing a Piece

    func hold(_ grip: BrowserLayoutEditorGrip, of placement: BrowserLayoutPlacement, at point: CGPoint) {
        let offset = placement.form.isAcross ? point.x - placement.frame.maxX : point.y - placement.frame.maxY
        hold = Hold(handle: .grip(grip, placement, offset: offset))
    }

    func hold(_ line: BrowserLayoutEditorShareLine) {
        hold = Hold(handle: .share(line))
    }

    /// Has what the finger holds follow it to `point`.
    func pull(to point: CGPoint) {
        guard var hold else { return }
        let edit: LayoutEdit
        switch hold.handle {
        case .grip(let grip, let placement, let offset):
            let sizing = BrowserLayoutEditorSizing(
                placement, by: grip, to: point, offset: offset, unit: MobileLayoutButtonLook.size.width)
            if sizing.isAtLimit, !hold.isAtLimit { refuse() }
            hold.isAtLimit = sizing.isAtLimit
            edit = .sized(as: sizing.kept, alongRun: grip.sizesRun)
        case .share(let line):
            edit = .shareLayoutRoom(
                ShareLayoutRoom(id: line.first.piece.id, otherID: line.second.piece.id, share: line.share(at: point)))
        }
        if edit != hold.edit, show(edit) { hold.edit = edit }
        self.hold = hold
    }

    /// Keeps what the finger made as it lets go, or nothing where the system
    /// took the finger away.
    func release(keeps: Bool) {
        guard let hold else { return }
        _ = settle(by: keeps ? hold.edit : nil)
        self.hold = nil
    }
}
