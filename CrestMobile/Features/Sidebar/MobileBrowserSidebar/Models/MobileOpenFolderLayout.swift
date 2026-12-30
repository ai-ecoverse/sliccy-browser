import CoreGraphics

/// Where an open tab group's name, panel and cards stand in the room its list
/// has: the panel in the middle, and the name above its leading end. Frames
/// are given from the room's leading top corner.
struct MobileOpenFolderLayout: Equatable {
    // MARK: - Static Variables

    /// The least the group keeps from the edges of the room.
    private static let margin = CrestSpacing.large
    /// What it keeps in a list as narrow as a sidebar, for its cards to stand
    /// two by two there as well.
    private static let narrowMargin = CrestSpacing.small
    private static let narrowRoom: CGFloat = 300
    /// The room around the cards inside the panel.
    static let inset = BrowserOpenTabsCards.sideInset
    /// The panel's corners, which run along those of the cards in it.
    static let cornerRadius = BrowserTabCard.cornerRadius + inset
    /// The widest a panel gets, however wide the list is.
    private static let widest: CGFloat = 420
    private static let headingGap = CrestSpacing.small

    // MARK: - Variables

    let cards: BrowserOpenTabsCards
    let card: BrowserTabCard
    let panel: CGRect
    let heading: CGRect

    // MARK: - Initializers

    /// The places of a group of `itemCount` cards in `room`, whose name takes
    /// `headingHeight`. `headHeight` is a tab row's height. The cards stand as
    /// the small ones on the group's own `folderCard` do, only larger, except
    /// that `isHalfFolded` has them as low as those on a half of a folded
    /// window.
    init?(
        room: CGSize, itemCount: Int, folderCard: BrowserTabCard, headHeight: CGFloat, headingHeight: CGFloat,
        isAccessibilitySize: Bool, isHalfFolded: Bool = false
    ) {
        let sideMargin = room.width < Self.narrowRoom ? Self.narrowMargin : Self.margin
        let width = min(room.width - 2 * sideMargin, Self.widest)
        let above = Self.margin + headingHeight + Self.headingGap
        let height = room.height - above - Self.margin
        guard width > 0, height > 0,
            let cards = BrowserOpenTabsCards(
                look: .grid, room: CGSize(width: width, height: height), headHeight: headHeight,
                isAccessibilitySize: isAccessibilitySize, isHalfFolded: isHalfFolded,
                groupPictureShape: isHalfFolded
                    ? nil : BrowserFolderCardPlateLayout(card: folderCard).openPictureShape)
        else { return nil }
        self.cards = cards
        card = cards.card(isLast: true)
        let lineCount = CGFloat((max(itemCount, 1) - 1) / cards.columnCount + 1)
        let whole = lineCount * (card.faceHeight + cards.spacing) - cards.spacing + 2 * Self.inset
        let size = CGSize(width: width, height: min(whole, height))
        panel = CGRect(
            origin: CGPoint(x: (room.width - width) / 2, y: max((room.height - size.height) / 2, above)), size: size)
        heading = CGRect(
            x: panel.minX, y: panel.minY - Self.headingGap - headingHeight, width: width, height: headingHeight)
    }

    // MARK: - Actions - Measuring

    /// Where the card at `index` rests while the panel is scrolled by `offset`.
    func cardFrame(at index: Int, scrolledBy offset: CGFloat) -> CGRect {
        CGRect(
            x: panel.minX + Self.inset + CGFloat(index % cards.columnCount) * (card.width + cards.spacing),
            y: panel.minY + Self.inset + CGFloat(index / cards.columnCount) * (card.faceHeight + cards.spacing)
                - offset,
            width: card.width, height: card.faceHeight)
    }
}
