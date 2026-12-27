import { BrowserCommand, UtilitySurface } from "@crest/contracts";

/** The command that shows each of the Library's lists, as the Mac's `BrowserUtilitySurface` names its own. */
export class UtilityCommands {
    // #region Static Variables

    private static readonly bySurface = new Map<UtilitySurface, BrowserCommand>([
        [UtilitySurface.archive, BrowserCommand.showArchive],
        [UtilitySurface.history, BrowserCommand.showHistory],
        [UtilitySurface.downloads, BrowserCommand.showDownloads],
        [UtilitySurface.library, BrowserCommand.toggleLibrary],
    ]);

    // #endregion

    // #region Constructors

    private constructor() {}

    // #endregion

    // #region Actions - Reading

    /** The command that shows `surface`. */
    public static showing(surface: UtilitySurface): BrowserCommand | null {
        return UtilityCommands.bySurface.get(surface) ?? null;
    }

    // #endregion
}
