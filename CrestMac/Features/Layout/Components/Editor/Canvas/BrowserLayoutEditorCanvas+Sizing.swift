import AppKit
import SwiftUI

extension BrowserLayoutEditorCanvas {
    // MARK: - Actions - Sizing

    /// Sizes `placement`'s piece by `grip` to reach `point`. Dragged past its
    /// least, its grabber and its chip's count turn red and the piece shakes;
    /// pushed below the pins it holds, the pins shake. A piece whose edge
    /// follows the grabber stands as long as the pointer reaches.
    func size(_ placement: Placement, by grip: BrowserLayoutEditorGrip, to point: CGPoint) {
        let sizing = BrowserLayoutEditorSizing(
            placement, by: grip, to: point, offset: gripOffset, unit: BrowserLayoutPlan.unit)
        let piece = sizing.shown
        let atLimit = sizing.isAtLimit
        if grip.sizesRun { stretch = sizing.length.map { .init(id: piece.id, length: $0) } }
        // Each new size the grabber snaps to ticks once under the pointer.
        let settled = sizing.kept
        if let snapped, snapped != settled {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        snapped = settled
        draft(piece)
        let heldByPins = !atLimit && grip.sizesRun && isHeldByPins(placement, at: point)
        if (atLimit || heldByPins) != isAtLimit {
            isAtLimit = atLimit || heldByPins
            if isAtLimit {
                shake([piece.id], contents: heldByPins)
                NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
            }
            placeGrips()
            placeChip()
        }
    }

    /// Splits the room the two pieces either side of `line` share where the
    /// line is dragged to `point`, snapped to quarters and thirds, each new
    /// share ticking once under the pointer.
    func share(along line: BrowserLayoutEditorShareLine, to point: CGPoint) {
        let share = line.share(at: point)
        guard share != snappedShare else { return }
        snappedShare = share
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        session.draftShare(line.first.piece, with: line.second.piece, share: share)
        placeShareLine()
    }

    /// Whether the pins `placement`'s piece holds stand it longer than its
    /// grabber at `point` reaches, as drafted now.
    private func isHeldByPins(_ placement: Placement, at point: CGPoint) -> Bool {
        guard placement.holdsPins, let drafted = measure?.frames.placement(of: placement.piece.id) else {
            return false
        }
        let isAcross = placement.form.isAcross
        let reached = (isAcross ? point.x : point.y) - gripOffset
        let end = isAcross ? drafted.frame.maxX : drafted.frame.maxY
        return reached < end - BrowserLayoutPlan.unit / 2
    }

    /// Has the session draw `piece` at its size, and draws the piece being
    /// sized as long as its edge stands, which the session's draft doesn't
    /// change between sizes.
    func draft(_ piece: LayoutPiece) {
        let drafted = session.sizing
        session.size(piece, alongRun: resizingGrip.sizesRun)
        if session.sizing == drafted, stretch != drawnStretch { place(redraws: false) }
    }
}
