import SwiftUI

/// Takes every touch the tray and the grips don't, so nothing under it acts
/// while its window is being arranged. A finger it is given on a grabber drags
/// that.
struct MobileLayoutTouches: View {
    // MARK: - Variables

    let session: MobileLayoutEditorSession
    let ground: MobileLayoutGround

    // MARK: - Actions - Drawing

    var body: some View {
        let grips = MobileLayoutPieceGrips(session: session, ground: ground)
        Color.clear
            .contentShape(.rect)
            .onTapGesture(coordinateSpace: .global) { tap(at: ground.reading($0)) }
            .gesture(
                MobileLayoutCarry(
                    lift: {
                        let point = ground.reading($0)
                        if !grips.take(at: point) { session.lift(at: point, on: ground) }
                    },
                    move: {
                        let point = ground.reading($0)
                        if session.hold == nil { session.carry(to: point) } else { session.pull(to: point) }
                    },
                    drop: {
                        if session.hold == nil { session.drop() } else { session.release(keeps: true) }
                    },
                    cancel: {
                        if session.hold == nil { session.cancel() } else { session.release(keeps: false) }
                    })
            )
            .accessibilityHidden(true)
    }

    // MARK: - Actions

    /// Over the system's column the badge gets no touch of its own.
    private func tap(at point: CGPoint) {
        if let picked = session.picked, MobileLayoutRemoveBadge.isPressed(at: point, in: session, on: ground) {
            session.remove(picked.piece.id)
        } else {
            session.pick(at: point, on: ground)
        }
    }
}

/// The part of `MobileLayoutTouches` over the system's column. The toolbar
/// that draws the column takes every touch there, even while it holds nothing,
/// so this goes over the whole of it.
struct MobileLayoutColumnTouches: View {
    // MARK: - Variables

    let session: MobileLayoutEditorSession

    // MARK: - Actions - Drawing

    var body: some View {
        GeometryReader { _ in
            if session.isActive, let ground = session.ground, let column = ground.placement.column,
                !ground.columnRunsAcross
            {
                let room = ground.room(of: column.edge)
                MobileLayoutTouches(session: session, ground: ground)
                    .frame(width: room.width, height: room.height)
                    .position(x: room.midX, y: room.midY)
            }
        }
        .ignoresSafeArea()
    }
}
