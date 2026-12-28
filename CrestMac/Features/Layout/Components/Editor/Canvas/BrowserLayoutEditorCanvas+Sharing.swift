import AppKit
import SwiftUI

extension BrowserLayoutEditorCanvas {
    // MARK: - Actions - Sharing

    /// The line between the selected piece and the one it grows beside,
    /// while nothing is carried or sized.
    var shareLine: BrowserLayoutEditorShareLine? {
        guard session.drag == nil, resizing == nil, let id = sharing?.first.piece.id ?? scene?.selection,
            let measure
        else { return nil }
        return BrowserLayoutEditorShareLine.line(in: measure.frames.placements, for: id)
    }

    func setShareHovered(_ isHovered: Bool) {
        guard isHovered != isShareHovered else { return }
        isShareHovered = isHovered
        placeShareLine()
    }

    /// Draws the share line in Crest blue, thicker under the pointer or
    /// while dragged, the chip on it reading both shares while it is.
    func placeShareLine() {
        guard let line = shareLine else {
            if shareMark?.isHidden == false { window?.invalidateCursorRects(for: self) }
            shareMark?.isHidden = true
            shareChip?.isHidden = true
            return
        }
        let widened: CGFloat = sharing != nil || isShareHovered ? 1 : 0
        let rect = drawn(line.rect).insetBy(dx: line.isAcross ? -widened : 0, dy: line.isAcross ? 0 : -widened)
        let mark = shareMark ?? makeShareMark()
        if mark.isHidden || mark.frame != rect { window?.invalidateCursorRects(for: self) }
        mark.frame = rect
        mark.layer?.cornerRadius = min(rect.width, rect.height) / 2
        mark.layer?.backgroundColor = color(BrowserLayoutEditorGrabber.held)
        mark.isHidden = false
        guard sharing != nil else {
            shareChip?.isHidden = true
            return
        }
        let content = BrowserLayoutEditorShareChip(share: line.share)
        let chip = shareChip ?? host(content, reportsSize: true)
        shareChip = chip
        chip.rootView = content
        let size = chip.intrinsicContentSize
        var origin = CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2)
        origin.x = min(max(origin.x, 4), bounds.maxX - size.width - 4)
        origin.y = min(max(origin.y, 4), bounds.maxY - size.height - 4)
        chip.frame = CGRect(origin: origin, size: size)
        chip.isHidden = false
    }

    private func makeShareMark() -> NSView {
        let mark = NSView()
        mark.wantsLayer = true
        mark.layer?.zPosition = Depth.chrome
        addSubview(mark)
        shareMark = mark
        return mark
    }
}
