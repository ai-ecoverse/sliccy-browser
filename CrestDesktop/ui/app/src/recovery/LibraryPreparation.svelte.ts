import { WindowChromeLabel } from "@crest/contracts";

/**
 * Whether a launch says its library is being prepared, as the Mac's
 * `BrowserApplicationLaunch` does: once the core has taken a moment to open
 * it, as when an update moves a large one into new files. The core opens the
 * library on the browser process's main thread, which shows nothing new of
 * its own meanwhile, so the window's first frame is on screen before that
 * starts, and the message is drawn into it.
 */
export class LibraryPreparation {
    // #region Static Variables

    /** How long the library opens, in milliseconds, before the window says so. */
    private static readonly patience = 1000;

    /** The longest the library waits, in milliseconds, for the window's first frame. */
    private static readonly frameLimit = 100;

    // #endregion

    // #region Variables

    /** Whether the message shows. It stays until the window has something else to show. */
    public shown: boolean;

    public readonly title = WindowChromeLabel.preparingLibrary.text;

    // #endregion

    // #region Constructors

    public constructor() {
        this.shown = $state(false);
    }

    // #endregion

    // #region Actions - Waiting

    /** Answers what `open` opens, showing the message if it takes longer than a moment. */
    public async during<T>(open: () => Promise<T>): Promise<T> {
        await this.firstFrame();
        const wait = setTimeout(() => (this.shown = true), LibraryPreparation.patience);
        try {
            return await open();
        } finally {
            clearTimeout(wait);
        }
    }

    /** Waits until the window's first frame is drawn: the frame after it begins then. A hidden window draws none. */
    private firstFrame(): Promise<void> {
        if (document.hidden) return Promise.resolve();
        return new Promise((resolve) => {
            setTimeout(resolve, LibraryPreparation.frameLimit);
            requestAnimationFrame(() => requestAnimationFrame(() => resolve()));
        });
    }

    // #endregion
}
