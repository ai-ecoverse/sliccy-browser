import type { Intent, KeyCap, KeyCombination } from "@crest/contracts";

import type { ShortcutSubject } from "./ShortcutSubject";

/**
 * A change a person asked for in one row, as the Mac's
 * `BrowserShortcutRequest`: keys for its subject, or its default keys back.
 */
export class ShortcutRequest {
    // #region Variables

    /** The row it was asked for in, which answers it. */
    public readonly rowId: string;
    public readonly subject: ShortcutSubject;
    /** The keys pressed, or null to go back to the default ones. */
    public readonly keys: KeyCombination | null;
    /** The default keys as they are written, for a row going back to them. */
    public readonly defaultCaps: readonly KeyCap[];

    // #endregion

    // #region Constructors

    public constructor(
        rowId: string,
        subject: ShortcutSubject,
        keys: KeyCombination | null,
        defaultCaps: readonly KeyCap[] = [],
    ) {
        this.rowId = rowId;
        this.subject = subject;
        this.keys = keys;
        this.defaultCaps = defaultCaps;
    }

    // #endregion

    // #region Actions - Sending

    /** What asks the core for it, or null for keys its subject can never have. */
    public intent(takesKeys: boolean): Intent | null {
        return this.keys ? this.subject.assigning(this.keys, takesKeys) : this.subject.resetting(takesKeys);
    }

    // #endregion
}
