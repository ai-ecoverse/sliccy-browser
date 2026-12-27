import AppKit

extension BrowserLayoutEditorGrip {
    // MARK: - Actions - Reading

    /// The pointer over it: the frame-resize pointer for its edge or corner.
    func cursor(for placement: BrowserLayoutPlacement) -> NSCursor {
        let across = movesAcross(placement)
        let bottom = movesBottom(placement)
        let position: NSCursor.FrameResizePosition =
            switch (across, bottom, isLeading) {
            case (true, true, true): .bottomLeft
            case (true, true, false): .bottomRight
            case (true, false, true): .left
            case (true, false, false): .right
            default: .bottom
            }
        return NSCursor.frameResize(position: position, directions: .all)
    }
}

extension BrowserLayoutEditorShareLine {
    // MARK: - Variables

    /// The pointer over it.
    var cursor: NSCursor {
        isAcross ? .resizeLeftRight : .resizeUpDown
    }
}
