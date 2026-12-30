import type { BrowserCommand } from "@crest/contracts";

import type { SettingsSearch } from "../SettingsSearch";

/** A row of the sidebar that opens something over the window rather than a page, as the mark at its end says. */
export abstract class SettingsOverWindowRow {
    // #region Abstract Methods

    public abstract readonly id: string;
    public abstract readonly title: string;
    public abstract readonly help: string;
    public abstract readonly symbol: string;

    /** What the row does, whose keys its help names. */
    public abstract readonly command: BrowserCommand;

    /** Whether what the person typed in `search` finds the row. */
    public abstract isFoundBy(search: SettingsSearch): boolean;

    /** Opens what the row is for. */
    public abstract open(): void;

    // #endregion
}
