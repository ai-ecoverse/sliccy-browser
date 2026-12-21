import type { ShellPictureSize } from "@crest/core-client";

/**
 * Where a download's picture stands, as the Mac's
 * `BrowserDownloadThumbnail.Style`: a Library row's icon, a Library tile's
 * card, or a file in the Library button's corner, piled up or in the
 * button's list. Each keeps the file's own proportions within its room, a
 * text file's drawn as the page it would print on.
 */
export class DownloadThumbnailStyle {
    // #region Static Variables

    /** A row's picture, small enough to stand in the column the Library's other icons keep. */
    public static readonly row = new DownloadThumbnailStyle("row", 28, 28, 17);

    /** A tile's card, which the file lies on a little in from its edge, its corners following the card's. */
    public static readonly tile = new DownloadThumbnailStyle("tile", null, 44, 22);

    /** A file in the Library button's corner: whole within its square, as a page or a photo lies on a desk. */
    public static readonly pile = new DownloadThumbnailStyle("pile", 40, 40, 22);

    /** The size a card asks the system to draw at, where the style has no frame of its own: the Mac's. */
    private static readonly cardRequest = { width: 240, height: 168 };

    // #endregion

    // #region Variables

    /** The style's name, which its look in `library.css` follows. */
    public readonly name: string;

    /** The square the picture fits in, in points, or null for the room its card gives it. */
    public readonly frame: number | null;

    /** How large the file's icon stands where the system draws no picture of its contents. */
    public readonly iconSize: number;

    /** How large the file's kind or phase shows before there is a picture. */
    public readonly glyphSize: number;

    // #endregion

    // #region Constructors

    private constructor(name: string, frame: number | null, iconSize: number, glyphSize: number) {
        this.name = name;
        this.frame = frame;
        this.iconSize = iconSize;
        this.glyphSize = glyphSize;
    }

    // #endregion

    // #region Actions - Drawing

    /** The size the system is asked to draw the file at, at the screen's density. */
    public requestSize(scale: number): ShellPictureSize {
        const { frame } = this;
        const room = frame === null ? DownloadThumbnailStyle.cardRequest : { width: frame, height: frame };
        return { ...room, scale };
    }

    // #endregion
}
