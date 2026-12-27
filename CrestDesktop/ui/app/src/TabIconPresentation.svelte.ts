import { NativeView, TabIconMode, type TabState, TabSurface } from "@crest/contracts";
import { ShellTransport } from "@crest/core-client";

import { EmojiIcon } from "./appearance/EmojiIcon";
import type { Session } from "./Session";
import { TabIconImage } from "./TabIconImage.svelte";
import { TabIconImages } from "./TabIconImages";

// #region Types

/** The tab and page supplying a tab icon. */
export interface TabIconInput {
    readonly session: Session;
    readonly tab: TabState;
    readonly pageId: string | null;
}

// #endregion

/** A tab's icon source, as in the Mac's TabStateFaviconView. */
export class TabIconPresentation {
    // #region Static Variables

    /** A shell-hosted document must ask the engine for page images. */
    private static readonly insideCrest = ShellTransport.available();

    // #endregion
    // #region Variables

    private readonly input: TabIconInput;
    private readonly image: TabIconImage;

    /** Whether the tab wears the app's icon for its guide. */
    public get isGuide(): boolean {
        const { tab } = this.input;
        return tab.surface === TabSurface.nativeView && tab.nativeView === NativeView.gettingStarted;
    }

    /** The bundled or engine image, with an offline development fallback. */
    public get current(): string | null {
        const { tab } = this.input;
        const bundled = TabIconImages.shared.bundled.get(tab.id);
        if (bundled) return bundled;
        if (TabIconPresentation.insideCrest || this.image.current) return this.image.current;
        return this.developmentIcon(tab.url);
    }

    /** What stands in for the image while there is none. */
    public get symbol(): string {
        return TabIconPresentation.symbolOf(this.input.tab);
    }

    // #endregion

    // #region Constructors

    /** Reads the icon from the tab and page the view presents. */
    public constructor(input: TabIconInput) {
        this.input = input;
        this.image = new TabIconImage(input);
    }

    // #endregion

    // #region Actions - Symbols

    /**
     * What stands in for `tab`'s image: its emoji, or the globe on a web page,
     * whose tab can still name the symbol of what it showed before, such as a
     * Start Page. Anything else names its own.
     */
    public static symbolOf(tab: TabState): string {
        const isPlainPage = tab.surface === TabSurface.webPage && !EmojiIcon.parse(tab.symbol);
        return isPlainPage ? TabIconMode.webSymbol : tab.symbol;
    }

    // #endregion

    // #region Actions - Development

    private developmentIcon(address: string | null): string | null {
        const url = address && URL.parse(address);
        return url && url.protocol.startsWith("http") ? `${url.origin}/favicon.ico` : null;
    }

    // #endregion
}
