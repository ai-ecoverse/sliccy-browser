import type { BrowserCommand, Intent, KeyCombination, SettingsLabel } from "@crest/contracts";

/**
 * What a row of the shortcut settings gives keys to, one command or every
 * number of a target at once, as the Mac's `BrowserShortcutSubject`.
 */
export abstract class ShortcutSubject {
    // #region Abstract Methods

    /** What the row and assistive technology call it. */
    public abstract get title(): string;

    /** What the row says while it waits for the keys. */
    public abstract get keysPrompt(): SettingsLabel;

    /** Which keys it can have, for a person who pressed others. */
    public abstract get usableKeys(): SettingsLabel;

    /** The command the core knows its row by, any of the numbers for a row of them. */
    public abstract get command(): BrowserCommand;

    /** Leaves it without keys. */
    public abstract get clearing(): Intent;

    /** Gives it `keys`, from whoever holds them only when it `takesKeys`, or null for keys it can never have. */
    public abstract assigning(keys: KeyCombination, takesKeys: boolean): Intent | null;

    /** Puts it back on its default keys, taking them likewise. */
    public abstract resetting(takesKeys: boolean): Intent;

    // #endregion

    // #region Actions - Reading

    /** Whether it is what `subject` is, which each reading of the core's bindings makes anew. */
    public is(subject: ShortcutSubject): boolean {
        return this.title === subject.title;
    }

    // #endregion
}
