import SwiftUI

/// What a tab group opens out of and closes back into: its card, where that
/// stands now. The card's plate becomes the panel, and each small picture on
/// it the card of its tab. Frames are given from the leading top corner of the
/// room the group stands in, like those of its `MobileOpenFolderLayout`.
struct MobileOpenFolderPassage: Equatable {
    // MARK: - Variables

    private let card: CGRect
    private let plate: BrowserFolderCardPlateLayout

    /// How large the card is drawn for its own measures.
    private var scale: CGFloat { card.width / plate.card.width }
    /// The part of the plate that shows, which the panel grows out of.
    var panel: CGRect { placed(plate.frame) }

    // MARK: - Initializers

    /// The passage between the card at `frame` in the window and the room at
    /// `room` there, or nil where the room has none of the card in it.
    init?(card frame: CGRect?, drawnAs card: BrowserTabCard, in room: CGRect, readsRightToLeft: Bool) {
        guard let frame, frame.width > 0, frame.intersects(room) else { return nil }
        self.card = CGRect(
            x: readsRightToLeft ? room.maxX - frame.maxX : frame.minX - room.minX, y: frame.minY - room.minY,
            width: frame.width, height: frame.height)
        plate = BrowserFolderCardPlateLayout(card: card)
    }

    // MARK: - Actions - Measuring

    /// Whether the plate shows a picture of the tab at `index` of the group.
    func showsPicture(at index: Int) -> Bool { index < plate.pictureCount }

    /// Where the small picture of the tab at `index` lies, or the last one for
    /// a tab the plate has no room for.
    func picture(at index: Int) -> CGRect {
        placed(plate.pictureFrame(at: min(index, plate.pictureCount - 1)))
    }

    private func placed(_ frame: CGRect) -> CGRect {
        CGRect(
            x: card.minX + frame.minX * scale, y: card.minY + frame.minY * scale, width: frame.width * scale,
            height: frame.height * scale)
    }
}
