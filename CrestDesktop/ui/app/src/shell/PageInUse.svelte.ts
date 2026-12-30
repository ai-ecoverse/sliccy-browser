import { untrack } from "svelte";

import { CapturePage, MovePageToWindow, ShowPage } from "@crest/contracts";

import type { Session } from "../Session";
import { PointerHold } from "./PointerHold";
import { WindowFrameState } from "./WindowFrameState";

/** The page a surface shows, and the element that embeds it. */
export interface PageInUseSource {
    /** The page the person can use here, or null while the surface shows none or is behind another. */
    readonly pageId: string | null;
    readonly element: HTMLElement | undefined;
}

/**
 * Tells the engine which page of the active window is in use, as the Mac's page does when it shows
 * (ChromiumNativePage's `show(in:takingFocus:)`). The engine holds a site's permission question back until its page is
 * the one in use, and takes only a window's first page for that by itself: an embedded page's focus never reaches it.
 * The keyboard stays with the control of Crest's that holds it, such as Find or a tab in the sidebar.
 */
export class PageInUse {
    // #region Static Variables

    /** How many frames to wait for the page's size, about two seconds, before it shows without one. */
    private static readonly sizeFrames = 120;

    // #endregion

    // #region Variables

    private readonly session: Session;
    private readonly source: PageInUseSource;

    /** The embed whose page has its size, which a page needs before it shows. */
    private sized = $state.raw<HTMLElement | null>(null);

    /** Whether the page's window is the one in use. Its frame reports far more often, as with each move over a caption. */
    private readonly isWindowActive = $derived.by(() => {
        const { shell } = this.session;
        return !!shell && WindowFrameState.frameOf(shell).active;
    });

    /** Whether the interface is getting the keyboard back now, which also tells the element that held it last. */
    private regainsKeyboard = false;

    // #endregion

    // #region Constructors

    /** Follows the page `source` shows, and the keyboard as it moves to that page. */
    public constructor(session: Session, source: PageInUseSource) {
        this.session = session;
        this.source = source;
        $effect(() => this.awaitSize());
        $effect(() => this.follow());
    }

    // #endregion

    // #region Actions - Following

    /**
     * Waits until the embed is laid out and its page has that size. A page shown before that draws in a window of no
     * height: a field that takes the keyboard by itself then scrolls the page to it, where the page stays. While the
     * interface is busy, as at a start with many tabs, the page hears its size well after the embed is laid out.
     */
    private awaitSize(): (() => void) | void {
        const { pageId, element } = this.source;
        if (!this.session.shell || !pageId || !element || element === untrack(() => this.sized)) return;
        let frame = 0;
        let stopped = false;
        const ask = (framesLeft: number): void => {
            frame = requestAnimationFrame(async () => {
                const isSized = framesLeft === 0 || (await this.hasSize(pageId));
                if (stopped) return;
                if (isSized) this.sized = element;
                else ask(framesLeft - 1);
            });
        };
        const observer = new ResizeObserver(() => {
            if (!element.offsetWidth || !element.offsetHeight) return;
            observer.disconnect();
            ask(PageInUse.sizeFrames);
        });
        observer.observe(element);
        return () => {
            stopped = true;
            observer.disconnect();
            cancelAnimationFrame(frame);
        };
    }

    /** Whether the engine has given the page a size: it takes no picture, even of one pixel, of a page without one. */
    private hasSize(pageId: string): Promise<boolean> {
        const area = { x: 0, y: 0, width: 1, height: 1 };
        return this.session.core
            .request(CapturePage({ pageId, captureId: crypto.randomUUID(), area, width: 1 }))
            .catch(() => false);
    }

    /** Only the active window reports, since showing a page also gives the page's window the keyboard. */
    private follow(): (() => void) | void {
        const { pageId, element } = this.source;
        if (!pageId || !element || element !== this.sized || !this.isWindowActive) return;
        const focused = document.activeElement;
        const isFree = !focused || focused === document.body || focused === element;
        // A drag's row leaves its list and lets go of the focus, but the drag still needs the keyboard here.
        const isDragging = untrack(() => PointerHold.shared.isHeld);
        if (isFree && !isDragging) this.show(pageId);
        // A page that holds the keyboard, such as a Peek over this one, stays the one in use.
        if (isDragging || (!isFree && !(focused instanceof HTMLEmbedElement))) this.select(pageId);
        const listening = new AbortController();
        window.addEventListener("focus", (event) => this.regain(event), { signal: listening.signal });
        element.addEventListener("focus", () => this.takeFocus(pageId), { signal: listening.signal });
        return () => listening.abort();
    }

    /** Notes the window's own focus. The element that had the keyboard hears its focus right after, in the same task. */
    private regain(event: FocusEvent): void {
        if (event.target !== window) return;
        this.regainsKeyboard = true;
        setTimeout(() => {
            this.regainsKeyboard = false;
        });
    }

    /**
     * Shows the page as its embed takes the keyboard. A press on the interface, such as on a tab in the sidebar, first
     * gives the keyboard back to the embed that had it last. Showing the page then would take it from the press, which
     * ends a drag.
     */
    private takeFocus(pageId: string): void {
        if (!this.regainsKeyboard) this.show(pageId);
    }

    /** Makes the page the one in use and gives it the keyboard. */
    private show(pageId: string): void {
        void this.session.core.request(ShowPage({ pageId })).catch(() => undefined);
    }

    /** Makes the page the one in use without the keyboard: a page moved into the window it is in is only selected. */
    private select(pageId: string): void {
        const { core, shellWindowId } = this.session;
        void core.request(MovePageToWindow({ pageId, windowId: shellWindowId })).catch(() => undefined);
    }

    // #endregion
}
