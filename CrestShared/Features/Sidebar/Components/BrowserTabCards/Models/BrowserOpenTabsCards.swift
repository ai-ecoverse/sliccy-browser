import SwiftUI

/// How a list stands its Space's open tabs as cards: the look the person
/// chose, in the room the list has, at their text size. It answers how many
/// cards stand side by side, how large each is, and how a drag moves among
/// them. A list without one draws rows.
struct BrowserOpenTabsCards: Equatable, Sendable {
    // MARK: - Types

    /// How tall a whole card is.
    private enum FaceHeight: Equatable {
        /// Its head over a picture this share of the card's width tall.
        case pictureShare(CGFloat)
        /// Its head over a picture as tall at every width.
        case picture(CGFloat)
        /// What the list leaves for one line of cards, between two heights,
        /// and no taller than the pictures it draws are kept.
        case room(ClosedRange<CGFloat>)

        func points(forWidth width: CGFloat, under headHeight: CGFloat, in room: CGFloat) -> CGFloat {
            switch self {
            case .pictureShare(let share): headHeight + (width * share).rounded()
            case .picture(let height): headHeight + height
            case .room(let heights):
                min(
                    max(room.rounded(.down), heights.lowerBound), heights.upperBound,
                    headHeight + (width * BrowserTabPictureShape.card.tallestAspectRatio).rounded(.down))
            }
        }
    }

    /// How much of the list's width the cards that show whole take.
    private struct Span: Equatable {
        var share: CGFloat = 1
        /// What stays free at each side.
        var inset: CGFloat = 0
        var widest = CGFloat.infinity

        func points(in room: CGFloat) -> CGFloat { min(room * share - 2 * inset, widest) }
    }

    /// One way cards stand together.
    private struct Arrangement: Equatable {
        /// Cards side by side, each as tall as the next, as on a Home Screen.
        static let grid = Arrangement(
            piles: false, leastWidth: 140, span: Span(inset: sideInset), largeTextSpan: Span(inset: sideInset),
            faceHeight: .pictureShare(0.95), spacing: gap, titleSizeStep: -4, cornerRadius: BrowserTabCard.cornerRadius,
            carry: .cards)
        /// The grid in one half of a partly folded window, which is short: its
        /// cards are a little narrower and much lower, so more of them show.
        static let foldedGrid = Arrangement(
            piles: false, leastWidth: 130, span: Span(inset: sideInset), largeTextSpan: Span(inset: sideInset),
            faceHeight: .picture(94), spacing: gap, titleSizeStep: -4, cornerRadius: BrowserTabCard.cornerRadius,
            carry: .cards)
        /// Cards in one pile, each over all but the top of the one before it.
        static let stack = Arrangement(
            piles: true, leastWidth: 140, span: Span(inset: sideInset, widest: 480),
            largeTextSpan: Span(inset: sideInset, widest: 480), faceHeight: .picture(286), spacing: gap,
            titleSizeStep: -2, cornerRadius: BrowserTabCard.cornerRadius, carry: .pile)
        /// Large cards in one line, one in the middle and the next ones
        /// showing at the sides.
        static let deck = Arrangement(
            piles: false, leastWidth: 140, span: Span(share: 2 / 3, widest: 268),
            largeTextSpan: Span(inset: 2 * sideInset, widest: 480), faceHeight: .room(180...456), spacing: 16,
            titleSizeStep: -2, cornerRadius: 26, carry: .cardsAcross)

        let piles: Bool
        /// The narrowest a card may be, which leaves room for the parts a drop
        /// can aim at.
        let leastWidth: CGFloat
        let span: Span
        /// The span at accessibility text sizes, where each card stands alone.
        let largeTextSpan: Span
        let faceHeight: FaceHeight
        /// How far apart two cards stand.
        let spacing: CGFloat
        let titleSizeStep: CGFloat
        let cornerRadius: CGFloat
        let carry: CarryArrangement
    }

    // MARK: - Static Variables

    static let sideInset: CGFloat = 16
    static let gap: CGFloat = 12
    /// What one line of cards keeps free over it and under it.
    static let lineInsets = EdgeInsets(top: 26, leading: 0, bottom: 40, trailing: 0)
    /// How much of a covered card's picture shows under its head.
    private static let coveredPictureHeight: CGFloat = 54

    private static let arrangements: [OpenTabsLook: Arrangement] = [.grid: .grid, .stack: .stack, .deck: .deck]
    /// The looks that stand another way in one half of a partly folded window.
    private static let foldedArrangements: [OpenTabsLook: Arrangement] = [.grid: .foldedGrid]

    // MARK: - Variables

    let look: OpenTabsLook
    let columnCount: Int
    let cardWidth: CGFloat
    /// The height of a whole card.
    let faceHeight: CGFloat
    /// What stays free beside a card of a line that rests in the middle, where
    /// its neighbors show.
    let lineMargin: CGFloat
    private let headHeight: CGFloat
    private let arrangement: Arrangement

    /// Whether each card covers all but the top of the one before it.
    var piles: Bool { arrangement.piles }
    /// Whether the cards stand in one line that scrolls sideways by itself.
    var movesSideways: Bool { look.movesSideways }
    /// How far apart two cards stand.
    var spacing: CGFloat { arrangement.spacing }
    /// How far apart two neighboring cards start.
    var stride: CGFloat { cardWidth + spacing }
    /// How wide the cards stand together.
    var width: CGFloat { CGFloat(columnCount) * stride - spacing }
    /// How a dragged tab travels among the cards.
    var carry: CarryArrangement { arrangement.carry }
    /// The measures the core lays the cards out by as a drag moves among
    /// them, or nil for a pile, which gives way as a list of rows does.
    var carryTiles: CarryTiles? {
        guard !piles else { return nil }
        let line = CarryTileRun(
            isAcross: true, tileWidth: cardWidth, tileHeight: faceHeight, spacing: spacing, lines: 1,
            lineSpacing: spacing)
        return CarryTiles(
            preferredColumns: columnCount, fillsLastLine: false, scale: 1, tileHeight: faceHeight,
            tileSpacing: spacing, minimumTileWidth: cardWidth, run: movesSideways ? line : nil, holds: nil,
            showsPlaces: false, opensPlace: false)
    }

    /// The height of the part of a card that the next one leaves in view.
    private var stripHeight: CGFloat { headHeight + Self.coveredPictureHeight }

    // MARK: - Initializers

    /// The cards of `chosen` in `room`, or nil for a look that draws rows.
    /// `headHeight` is a tab row's height, and `heightAbove` what one line of
    /// cards leaves in view over it.
    /// `isHalfFolded` tells that the room is one half of a partly folded
    /// window. `groupPictureShape` is how tall for its width a picture on a
    /// tab group's card stands, for the cards that group opens to: they stand
    /// two by two in that shape, as they do on it, however narrow the room is.
    /// Accessibility text sizes
    /// take the whole width for each card.
    init?(
        look chosen: OpenTabsLook, room: CGSize, headHeight: CGFloat, isAccessibilitySize: Bool,
        heightAbove: CGFloat = 0, isHalfFolded: Bool = false, groupPictureShape: CGFloat? = nil
    ) {
        let folded = isHalfFolded ? Self.foldedArrangements[chosen] : nil
        guard chosen.showsPictures, let arrangement = folded ?? Self.arrangements[chosen] else { return nil }
        let span = isAccessibilitySize ? arrangement.largeTextSpan : arrangement.span
        let width = max(span.points(in: room.width), arrangement.leastWidth)
        let fitting = Int((width + arrangement.spacing) / (arrangement.leastWidth + arrangement.spacing))
        let most = groupPictureShape == nil ? max(fitting, 1) : BrowserFolderCardPlateLayout.wholeColumnCount
        let columns = arrangement.piles || isAccessibilitySize ? 1 : most
        let cardWidth = (width - CGFloat(columns - 1) * arrangement.spacing) / CGFloat(columns)
        look = chosen
        self.headHeight = headHeight
        self.arrangement = arrangement
        columnCount = columns
        self.cardWidth = cardWidth
        faceHeight = (groupPictureShape.map(FaceHeight.pictureShare) ?? arrangement.faceHeight).points(
            forWidth: cardWidth, under: headHeight,
            in: room.height - heightAbove - Self.lineInsets.top - Self.lineInsets.bottom)
        lineMargin = max((room.width - cardWidth) / 2, 0)
    }

    // MARK: - Actions - Measuring

    /// A card of the list. The last one of a pile shows whole.
    func card(isLast: Bool) -> BrowserTabCard {
        BrowserTabCard(
            width: cardWidth, headHeight: headHeight, faceHeight: faceHeight,
            shownHeight: piles && !isLast ? stripHeight : faceHeight, titleSizeStep: arrangement.titleSizeStep,
            cornerRadius: arrangement.cornerRadius)
    }

    /// How tall a pile of `count` cards stands.
    func pileHeight(of count: Int) -> CGFloat {
        count > 0 ? CGFloat(count - 1) * stripHeight + faceHeight : 0
    }

    /// How wide one line of `count` cards stands. With none it keeps the room
    /// of the first.
    func lineWidth(of count: Int) -> CGFloat {
        CGFloat(max(count, 1)) * stride - spacing
    }
}

extension EnvironmentValues {
    /// How the person chose to see a Space's open tabs. Only an iPhone's or
    /// iPad's page of a Space sets it, so every other list keeps rows.
    @Entry var openTabsLook: OpenTabsLook = .rows
    /// The cards the list around stands its open tabs as, or nil for rows.
    @Entry var browserOpenTabsCards: BrowserOpenTabsCards?
    /// The sides on which the list ends inside the window rather than at its
    /// edge, as beside a docked page.
    @Entry var browserListInnerEdges: HorizontalEdge.Set = []
    /// The card the tab, Split View or group around draws itself as, or nil
    /// for a row.
    @Entry var browserTabCard: BrowserTabCard?
}
