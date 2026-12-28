import { type PaletteRemoteReply, ParseOpenSearchSuggestions } from "@crest/contracts";
import type { CrestCore, ShellFetched, ShellTransport } from "@crest/core-client";

// #region Types

/** The interaction whose edit owns a suggestion request. */
export interface PaletteSuggestionOrigin {
    /** Whether this revision still owns a reply. */
    isCurrent(revision: number): boolean;
}

// #endregion

/** Fetches only the suggestion address the core offered, as BrowserSearchSuggestionClient does on the Mac. */
export class PaletteSuggestionFetch {
    // #region Static Variables

    private static readonly maximumBytes = 64 * 1024;
    private static readonly timeout = 5000;
    private static readonly debounce = 250;

    // #endregion

    // #region Variables

    private readonly transport: ShellTransport | null;
    private readonly core: CrestCore;
    private readonly origin: PaletteSuggestionOrigin;

    // #endregion

    // #region Constructors

    /** Binds fetch and parse to the palette owning the current revision. */
    public constructor(shell: ShellTransport | null, core: CrestCore, origin: PaletteSuggestionOrigin) {
        this.transport = shell;
        this.core = core;
        this.origin = origin;
    }

    // #endregion

    // #region Actions - Fetching

    /** Parses a bounded successful reply still owned by the current edit. */
    public async reply(address: string, revision: number): Promise<PaletteRemoteReply | null> {
        const transport = this.transport;
        if (!transport) return null;
        await new Promise<void>((done) => setTimeout(done, PaletteSuggestionFetch.debounce));
        if (!this.origin.isCurrent(revision)) return null;
        const result = await this.response(transport, address);
        if (
            !this.origin.isCurrent(revision) ||
            !result ||
            result.status < 200 ||
            result.status > 299 ||
            result.text === null ||
            result.tooLarge
        )
            return null;
        const body = new TextEncoder().encode(result.text);
        if (body.byteLength > PaletteSuggestionFetch.maximumBytes) return null;
        const parsed = await this.core.query(ParseOpenSearchSuggestions({ body }));
        if (!this.origin.isCurrent(revision) || parsed.suggestions.length === 0) return null;
        return { address, suggestions: parsed.suggestions };
    }

    private async response(transport: ShellTransport, address: string): Promise<ShellFetched | null> {
        let timer: ReturnType<typeof setTimeout> | undefined;
        const late = new Promise<null>((done) => {
            timer = setTimeout(() => done(null), PaletteSuggestionFetch.timeout);
        });
        try {
            return await Promise.race([transport.fetchText(address), late]);
        } catch {
            return null;
        } finally {
            clearTimeout(timer);
        }
    }

    // #endregion
}
