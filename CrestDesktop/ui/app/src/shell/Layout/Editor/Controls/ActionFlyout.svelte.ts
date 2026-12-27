import type { BrowserCommand } from "@crest/contracts";

/** Whether a picker's flyout of actions is open, and what choosing one does. */
export class ActionFlyout {
    // #region Variables

    private readonly onChoose: (command: BrowserCommand) => void;
    private open = $state(false);

    public get isOpen(): boolean {
        return this.open;
    }

    // #endregion

    // #region Constructors

    public constructor(onChoose: (command: BrowserCommand) => void) {
        this.onChoose = onChoose;
    }

    // #endregion

    // #region Actions - Choosing

    public toggle(): void {
        this.open = !this.open;
    }

    public close(): void {
        this.open = false;
    }

    /** Hands on `command` and closes the flyout. */
    public choose(command: BrowserCommand): void {
        this.close();
        this.onChoose(command);
    }

    // #endregion
}
