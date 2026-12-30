import CoreGraphics

/// Where a tab group's card puts the plate under its head and the small
/// pictures on it: up to four, two by two, or in one line where only a strip
/// of the card shows. The group opens out of these places and closes back into
/// them. Frames are given from the card's leading top corner.
struct BrowserFolderCardPlateLayout: Equatable {
    // MARK: - Static Variables

    static let inset: CGFloat = 8
    /// The corners of a small picture.
    static let cornerRadius: CGFloat = 8
    private static let pictureLimit = 4
    /// How many pictures stand side by side on a whole card.
    static let wholeColumnCount = 2
    /// How wide a picture in a strip is for its height.
    private static let stripPictureShape: CGFloat = 1.4
    /// How tall for their width the pictures of an open group may stand.
    private static let openPictureShapes: ClosedRange<CGFloat> = 0.95...1.4
    /// The room a strip keeps after its pictures for the count.
    private static let stripCountWidth: CGFloat = 48

    // MARK: - Variables

    let card: BrowserTabCard

    /// The part of the plate that shows.
    var shownSize: CGSize {
        CGSize(width: card.pictureSize.width, height: max(card.shownHeight - card.headHeight, 0))
    }

    /// Where the part of the plate that shows lies in the card.
    var frame: CGRect { CGRect(origin: CGPoint(x: 0, y: card.headHeight), size: shownSize) }

    var pictureSize: CGSize {
        guard !card.isCovered else {
            let height = max(shownSize.height - 2 * Self.inset, 0)
            return CGSize(width: height * Self.stripPictureShape, height: height)
        }
        return CGSize(
            width: max((shownSize.width - 3 * Self.inset) / 2, 0),
            height: max((shownSize.height - 3 * Self.inset) / 2, 0))
    }

    /// How tall for its width a picture stands once the group is open: as it
    /// does on the card, so the group only grows. A strip's lie too flat.
    var openPictureShape: CGFloat {
        let size = pictureSize
        guard !card.isCovered, size.width > 0 else { return Self.openPictureShapes.lowerBound }
        return min(max(size.height / size.width, Self.openPictureShapes.lowerBound), Self.openPictureShapes.upperBound)
    }

    /// How many pictures stand side by side: two on a whole card, and in a
    /// strip as many as fit beside the count.
    var columnCount: Int {
        guard card.isCovered else { return Self.wholeColumnCount }
        let room = shownSize.width - Self.inset - Self.stripCountWidth
        return min(max(Int(room / (pictureSize.width + Self.inset)), 1), Self.pictureLimit)
    }

    /// The most pictures the plate holds.
    var pictureCount: Int { card.isCovered ? columnCount : Self.pictureLimit }

    // MARK: - Actions - Measuring

    /// Where the picture at `index` lies in the card.
    func pictureFrame(at index: Int) -> CGRect {
        let size = pictureSize
        return CGRect(
            x: frame.minX + Self.inset + CGFloat(index % columnCount) * (size.width + Self.inset),
            y: frame.minY + Self.inset + CGFloat(index / columnCount) * (size.height + Self.inset),
            width: size.width, height: size.height)
    }
}
