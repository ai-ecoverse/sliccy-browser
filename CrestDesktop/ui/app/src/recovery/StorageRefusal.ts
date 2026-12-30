/**
 * What the core's refusal to open its session says of it, as the Mac's
 * `BrowserSessionStartupFailure` reads one: whether a newer Crest wrote it,
 * and the free disk space, in bytes, opening it here waits for, or null.
 */
export class StorageRefusal {
    // #region Static Variables

    public static readonly unreadable = new StorageRefusal(false, null);
    public static readonly newerApp = new StorageRefusal(true, null);

    // #endregion

    // #region Variables

    public readonly requiresNewerApp: boolean;
    public readonly neededSpace: bigint | null;

    // #endregion

    // #region Constructors

    public constructor(requiresNewerApp: boolean, neededSpace: bigint | null) {
        this.requiresNewerApp = requiresNewerApp;
        this.neededSpace = neededSpace;
    }

    // #endregion
}
