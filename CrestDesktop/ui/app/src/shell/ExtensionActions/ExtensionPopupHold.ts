import type { ShellTransport } from "@crest/core-client";

import { PointerHold } from "../PointerHold";

/**
 * Keeps a floating sidebar out while an extension's popup is open, as the
 * Mac's BrowserSurfaceHoverTrackingView holds for a window opened from it. The
 * popup is a window of its own that takes the keyboard, and the shell doesn't
 * say when it closes, so this asks while one is open.
 */
export class ExtensionPopupHold {
    // #region Static Variables

    /** How often an open popup is asked after. */
    private static readonly interval = 250;

    /** How long the hold outlasts the popup, for the window to take the keyboard back. */
    private static readonly releaseDelay = 150;

    // #endregion

    // #region Variables

    private readonly shell: ShellTransport;
    private readonly extensionId: string;

    // #endregion

    // #region Constructors

    /** Holds for the popup of the extension `extensionId` in the window of `shell`. */
    public constructor(shell: ShellTransport, extensionId: string) {
        this.shell = shell;
        this.extensionId = extensionId;
    }

    // #endregion

    // #region Actions - Holding

    /** Runs the extension, holding until it answers without a popup or its popup closes. */
    public async run(
        pageId: string | null,
        anchor: DOMRect,
        profileId: string,
    ): ReturnType<ShellTransport["runExtension"]> {
        const release = PointerHold.extensionPopup.take();
        let showsPopup = false;
        try {
            const result = await this.shell.runExtension(this.extensionId, pageId, anchor, profileId);
            showsPopup = result.popup;
            return result;
        } finally {
            if (showsPopup) void this.follow().finally(release);
            else release();
        }
    }

    private async follow(): Promise<void> {
        do await this.wait(ExtensionPopupHold.interval);
        while (await this.isShown());
        await this.wait(ExtensionPopupHold.releaseDelay);
    }

    private async isShown(): Promise<boolean> {
        const shown = await this.shell.shownExtensionPopup().catch(() => null);
        return shown === this.extensionId;
    }

    private wait(milliseconds: number): Promise<void> {
        return new Promise((resolve) => setTimeout(resolve, milliseconds));
    }

    // #endregion
}
