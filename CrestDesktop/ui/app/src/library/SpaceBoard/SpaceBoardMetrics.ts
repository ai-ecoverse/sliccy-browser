import { DesignSpacing } from "@crest/contracts";

/**
 * The sizes the Space manager's board lays its cards out with, as the Mac's
 * `BrowserSpaceBoardMetrics`. A card is as wide as the window's sidebar,
 * which the board reads from the window's layout.
 */
export class SpaceBoardMetrics {
    // #region Static Variables

    /**
     * How far apart the cards stand: twice a group's card's padding and that
     * again, so two groups' cards side by side stand as far apart as each
     * stands out past its own cards.
     */
    public static readonly gap = DesignSpacing.extraExtraLarge.points;

    /** The board's padding around its cards. */
    public static readonly margin = DesignSpacing.extraLarge.points;

    /**
     * How far the pointer moves while pressed before a press carries the card:
     * farther than a row needs to lift, so a press on a row lifts the row.
     */
    public static readonly cardLiftDistance = 8;

    /** How far the grabber's press moves before it carries the card, which it picks up at once. */
    public static readonly grabberLiftDistance = 1;

    /** How tall the strip along a card's foot that holds its grabber is, as tall as the Space switcher it stands in for. */
    public static readonly grabberStripHeight = 34;

    public static readonly grabberWidth = 36;
    public static readonly grabberHeight = 5;

    /** How near the board's edge a carried item scrolls the board, and how far the board scrolls each frame at the edge. */
    public static readonly edgeScrollZone = 72;
    public static readonly edgeScrollStep = 18;

    /** How often, in milliseconds, the board scrolls while something carried stays near its edge. */
    public static readonly edgeScrollInterval = 16;

    /** How far the card under a group of Spaces stands out past the group's cards on every side. */
    public static readonly groupTrayPadding = DesignSpacing.small.points;

    /** How far past the board's edge a card starts as the cards are dealt, so its shadow starts hidden too. */
    public static readonly dealClearance = 24;

    /** How far one line of a mouse wheel moves the board (`BrowserSpaceBoardWheel.lineDistance`). */
    public static readonly wheelLineDistance = 16;

    /** The bar's height and the board's top, as the Mac's `BrowserChromeLayout.sidebarTitlebarHeight`. */
    public static readonly barHeight = 48;

    /** A card's corners, as the Mac's `BrowserSidebarPresentation.floatingCardCornerRadius`. */
    public static readonly cardRadius = 18;

    /** The width of the bar's options flyout (`BrowserSpaceManagerOptions.width`). */
    public static readonly optionsWidth = 280;

    // #endregion
}
