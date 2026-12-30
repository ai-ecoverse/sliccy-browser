import { entranceScale, motion } from "@crest/design";

import type { PresenceOptions } from "../../animation/MotionTypes";
import type { WaitingPermission } from "./WaitingPermission";
import type { WindowPrompts } from "./WindowPrompts.svelte";

// #region Types

/** The page a card speaks for. */
export interface PagePermissionSource {
    readonly pageId: string;
    /** Whether a palette covers the page, when its request waits. */
    readonly isCovered: boolean;
}

// #endregion

/**
 * The permission request of a page no Site Controls in the window speak for, a
 * Peek's or a Quick Window's, as the Mac's `BrowserPagePermissionCard` shows
 * one over its own page. Its buttons answer once it has shown long enough: a
 * press already on its way to the page, or to the request this one follows,
 * was never meant for it (`BrowserPageSiteCard.settled`).
 */
export class PagePermissionModel {
    // #region Static Variables

    /** How long a request shows before it is answered, as `BrowserWebPageSurfaceMetrics.siteCardAnswerDelay`. */
    private static readonly answerDelay = 500;

    // #endregion

    // #region Variables

    private readonly prompts: WindowPrompts | undefined;
    private readonly source: PagePermissionSource;
    private shownAt = 0;

    /** The card the keyboard went to, and what had it before. */
    private card: HTMLElement | null = null;
    private previousFocus: HTMLElement | null = null;

    /** The page's oldest request, or null while it asks nothing. */
    public readonly waiting: WaitingPermission | null;
    private readonly promptId: string | null;

    /** How the card comes and goes, from the corner it stands in. */
    public readonly entrance: PresenceOptions = {
        pose: { opacity: 0, scale: entranceScale },
        origin: "top right",
        timing: motion.floatingPane,
    };

    // #endregion

    // #region Constructors

    /** The request of the page `source` names among the window's `prompts`; make it while the card initializes. */
    public constructor(prompts: WindowPrompts | undefined, source: PagePermissionSource) {
        this.prompts = prompts;
        this.source = source;
        this.waiting = $derived(
            this.source.isCovered ? null : (this.prompts?.permissionOn(this.source.pageId) ?? null),
        );
        this.promptId = $derived(this.waiting?.promptId ?? null);
        $effect.pre(() => {
            if (this.promptId) this.shownAt = performance.now();
        });
        $effect(() => (this.promptId ? () => this.returnFocus() : undefined));
    }

    // #endregion

    // #region Actions - Focus

    /** Notes what had the keyboard before it came to `card`. */
    public takeFocus(event: FocusEvent, card: HTMLElement): void {
        const from = event.relatedTarget;
        this.card = card;
        if (from instanceof HTMLElement && !card.contains(from)) this.previousFocus = from;
    }

    /** Hands the keyboard back as the request goes, so typing goes on before its card has faded. */
    private returnFocus(): void {
        const { card, previousFocus } = this;
        this.card = null;
        this.previousFocus = null;
        const active = document.activeElement;
        const isLost = active === document.body || card?.contains(active);
        if (card && isLost && previousFocus?.isConnected) previousFocus.focus({ preventScroll: true });
    }

    // #endregion

    // #region Actions - Pressing

    /** Keeps a press from the card while its request has only just shown. */
    public holdEarly(event: Event): void {
        if (performance.now() - this.shownAt >= PagePermissionModel.answerDelay) return;
        event.preventDefault();
        event.stopPropagation();
    }

    // #endregion
}
