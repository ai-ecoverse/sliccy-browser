import type { KeyCap, SettingsLabel } from "@crest/contracts";

import type { ShortcutRequest } from "./ShortcutRequest";
import type { ShortcutsModel } from "./ShortcutsModel.svelte";

/**
 * What a row asks before it can do what a person asked for, as the Mac's
 * `BrowserShortcutQuestion`: who has the keys they pressed, or why those
 * can't be used, and the one way on beside Cancel.
 */
export abstract class ShortcutQuestion {
    // #region Variables

    protected readonly request: ShortcutRequest;
    /** The keys it is about, or none for keys nothing can have. */
    public readonly caps: readonly KeyCap[];
    public readonly message: string;

    /** The row that asks it. */
    public get rowId(): string {
        return this.request.rowId;
    }

    // #endregion

    // #region Constructors

    protected constructor(request: ShortcutRequest, caps: readonly KeyCap[], message: string) {
        this.request = request;
        this.caps = caps;
        this.message = message;
    }

    // #endregion

    // #region Abstract Methods

    /** What the way on is called. */
    public abstract get answerTitle(): SettingsLabel;

    /** Goes that way in `model`. */
    public abstract answer(model: ShortcutsModel): void;

    // #endregion
}
