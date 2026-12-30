import { tick, untrack } from "svelte";

import type { LayoutEdge } from "@crest/contracts";
import type { ShellTransport } from "@crest/core-client";
import { motion as tokens } from "@crest/design";

import { Timed } from "../../animation/Timed";
import type { WindowAppearance } from "../../appearance/WindowAppearance.svelte";
import { SpecialKey } from "../../core/SpecialKey";
import { ShownPage } from "../ShownPage";
import { SidebarSlotModel } from "../SidebarSlotModel.svelte";

// #region Types

/** The bar along one edge of the window, and what may keep it out. */
export interface EdgeRevealSource {
    readonly shell: ShellTransport | null;
    readonly appearance: WindowAppearance;
    readonly edge: LayoutEdge;
    /** Whether the bar hides off its edge until something brings it out. */
    readonly hides: boolean;
    /** Whether something in the bar needs the person, such as a site's request or the palette at its field. */
    readonly isNeeded: boolean;
    /** Whether a menu or a piece's popover shows, which holds a bar that is out. */
    readonly showsMenu: boolean;
}

interface Point {
    readonly x: number;
    readonly y: number;
}

// #endregion

/**
 * A bar that hides off its edge of the window and slides in over the page, as
 * the Mac's `BrowserLayoutEdgeReveal`: for the pointer at the edge, for the
 * keyboard, or for something in it that needs an answer. It follows the
 * sidebar's reveal delay and retreat margin, and stays out while the pointer,
 * the keyboard or a menu holds it.
 *
 * Windows keeps the pointer from the interface over the window's caption, so
 * the shell reports it there while a bar along the top hides.
 */
export class EdgeReveal {
    // #region Static Variables

    /** What opens out of the bar's address field and counts as the bar under the pointer. */
    private static readonly panel = ".site-control-panel:not([inert])";

    /** How long a pointer that left through a side has to turn up over the window's top corner, in milliseconds. */
    private static readonly cornerGrace = 100;

    // #endregion

    // #region Variables

    private readonly source: EdgeRevealSource;
    private revealed = $state(false);
    private focusInside = $state(false);
    /** Whether the person asked for the bar with a click or a key, which holds it until they dismiss it. */
    private isHeld = $state(false);
    /** Whether the pointer left the window through the bar's edge, where the bar still counts as under it. */
    private isPast = false;
    /** Whether the shell last said the pointer left the caption over the window's top. */
    private wasAbove = false;
    /** Whether a press on the page closed what the bar held out for, so the bar goes and nothing comes over the press. */
    private isPressedPast = $state(false);
    private pointer: Point | null = null;
    private reaching: ReturnType<typeof setTimeout> | undefined;
    /** Whether the caption's reports are what the bar is on its way out for. */
    private reachesByCaption = false;
    private retreating: number | null = null;
    /** Runs while a pointer that left through a side may still turn up over the corner, on its way over the top. */
    private leaving: ReturnType<typeof setTimeout> | undefined;

    /** The bar while it is on screen. */
    public element = $state.raw<HTMLElement | null>(null);

    /** Whether the bar hides, and so lies over the page rather than beside it. */
    public get hides(): boolean {
        return this.source.hides;
    }

    /** Whether the bar is off its edge now. */
    public get isConcealed(): boolean {
        return this.hides && !this.revealed;
    }

    /** Whether the bar stands along the window's top, where Windows has the pointer over the caption. */
    private get tracksCaption(): boolean {
        return this.source.edge.inward.y > 0;
    }

    /** How deep along its edge the pointer brings the bar out. */
    public get reachDepth(): number {
        return this.source.appearance.current.sidebarRevealWidth;
    }

    /** Whether the pages must let the interface see the pointer, to know when it leaves the bar. */
    public get tracksRetreat(): boolean {
        return (
            this.hides &&
            this.revealed &&
            !this.isPressedPast &&
            (this.isHeld || !this.focusInside) &&
            !this.source.isNeeded &&
            !this.source.showsMenu &&
            !this.source.shell?.frame.inMoveSizeLoop
        );
    }

    /**
     * Whether the page keeps the retreat margin past the bar, as it does past a floating sidebar, so a press lands
     * there. A bar the person asked for takes the whole page, whose first press puts it away.
     */
    public get sparesMargin(): boolean {
        return this.tracksRetreat && !this.isHeld;
    }

    /** The bar's slide, on the sidebar's springs and at its pace. */
    public get transition(): string {
        return this.timing.transition("translate");
    }

    /** The slide's duration and easing, for what makes room for the bar with it. */
    public get pace(): string {
        return this.hides ? this.timing.pace : "0ms";
    }

    private get timing(): Timed {
        const spring = this.isConcealed ? tokens.sidebarRetreat : tokens.sidebarReveal;
        const visualDuration = spring.visualDuration * this.source.appearance.sidebarMotionFactor;
        return Timed.of({ ...spring, visualDuration });
    }

    /** Where the bar stands from its place: off its edge by its own depth while it is concealed. */
    public get translate(): string {
        const { x, y } = this.source.edge.inward;
        return this.isConcealed ? `${-100 * x}% ${-100 * y}%` : "0 0";
    }

    // #endregion

    // #region Constructors

    /** Follows the pointer, the window and what the bar holds for as long as the bar hides. */
    public constructor(source: EdgeRevealSource) {
        this.source = source;
        $effect(() => {
            if (!this.hides) return;
            return untrack(() => this.follow());
        });
        $effect(() => {
            const { isNeeded } = this.source;
            void this.source.showsMenu;
            if (!this.hides) return;
            untrack(() => {
                if (isNeeded) this.show();
                this.retreatSoon();
            });
        });
    }

    // #endregion

    // #region Actions - Revealing

    /** The pointer reached the bar's edge, which brings the bar out after the sidebar's delay. */
    public reach(): void {
        if (!this.isConcealed || this.reaching !== undefined || !this.isActive()) return;
        this.reaching = setTimeout(() => {
            this.reaching = undefined;
            this.show();
        }, this.source.appearance.current.sidebarRevealDelay);
    }

    /** Brings the bar out at once and holds it, as a click on its edge asks. */
    public hold(): void {
        if (!this.hides) return;
        this.isHeld = true;
        this.show();
    }

    /** Brings the bar out and gives its first control the keyboard. */
    public async focusFirst(): Promise<void> {
        if (!this.hides) return;
        this.hold();
        await tick();
        this.element?.querySelector<HTMLElement>("button:not(:disabled)")?.focus({ preventScroll: true });
    }

    /** Brings out a bar that holds `control`, so what opens from it has somewhere to open. */
    public async bringOut(control: Element | null): Promise<void> {
        if (!this.isConcealed || !control || !this.element?.contains(control)) return;
        this.show();
        await tick();
        await Promise.allSettled(this.element.getAnimations().map((animation) => animation.finished));
    }

    /** Puts the bar away, giving the page the keyboard where `returnsFocus`. */
    public dismiss(returnsFocus: boolean): void {
        this.isHeld = false;
        this.isPast = false;
        this.focusInside = false;
        this.pointer = null;
        this.forgetReach();
        this.forgetCorner();
        this.revealed = false;
        if (returnsFocus) ShownPage.focus();
    }

    /** Escape in the bar puts it away. */
    public keyDown(event: KeyboardEvent): void {
        if (!this.hides || !SpecialKey.escape.matches(event) || event.defaultPrevented) return;
        event.preventDefault();
        this.dismiss(true);
    }

    /** The keyboard came to the bar or left it. */
    public focusMoved(): void {
        queueMicrotask(() => {
            const active = document.activeElement;
            this.focusInside = Boolean(this.element?.contains(active) && active?.matches(":focus-visible"));
            this.retreatSoon();
        });
    }

    // #endregion

    // #region Actions - Retreating

    private show(): void {
        this.forgetReach();
        this.isPressedPast = false;
        this.revealed = true;
    }

    private forgetReach(): void {
        clearTimeout(this.reaching);
        this.reaching = undefined;
    }

    private isActive(): boolean {
        const { shell } = this.source;
        return shell ? shell.frame.active : document.hasFocus();
    }

    /**
     * Keeps the bar a moment for a pointer that left through a side. On a slow way out over a top corner, Windows
     * reports it over the window's sizing border there only after the page has said it left.
     */
    private awaitCorner(): void {
        clearTimeout(this.leaving);
        this.leaving = setTimeout(() => {
            this.leaving = undefined;
            this.retreatSoon();
        }, EdgeReveal.cornerGrace);
    }

    private forgetCorner(): void {
        clearTimeout(this.leaving);
        this.leaving = undefined;
    }

    /** Lets the bar go once the page's and the caption's reports of the pointer, which come apart, are both in. */
    private retreatSoon(): void {
        if (this.retreating !== null || !this.revealed) return;
        this.retreating = requestAnimationFrame(() => {
            this.retreating = null;
            if (this.hides && this.revealed && !this.keepsBar()) this.revealed = false;
        });
    }

    private keepsBar(): boolean {
        const { isNeeded, showsMenu, shell } = this.source;
        if (isNeeded || showsMenu) return true;
        if (!this.isActive()) return false;
        if (this.leaving !== undefined) return true;
        const isSizing = shell?.frame.inMoveSizeLoop || shell?.frame.maximizeHovered;
        return (
            this.isHeld ||
            this.isPast ||
            this.isAbove() ||
            this.focusInside ||
            Boolean(isSizing) ||
            this.isUnderPointer()
        );
    }

    /** Whether the pointer is on the bar, within the sidebar's retreat margin of it, or on a panel it opened. */
    private isUnderPointer(): boolean {
        const { element, pointer } = this;
        const depth = this.pointerDepth();
        if (!element || depth === null) return false;
        const reach = this.source.edge.isSide ? element.offsetWidth : element.offsetHeight;
        if (depth <= reach + SidebarSlotModel.retreatMargin) return true;
        const isOnPage = pointer !== null && this.captionPointer() === null;
        const panel = isOnPage && document.elementFromPoint(pointer.x, pointer.y)?.closest(EdgeReveal.panel);
        return Boolean(panel && element.contains(panel));
    }

    /** Whether the pointer is where it brings the bar out. */
    private isAtEdge(): boolean {
        const depth = this.pointerDepth();
        return depth !== null && depth <= this.reachDepth;
    }

    /**
     * How far in from the bar's edge the pointer is, or null where nothing knows. The caption's report is the
     * newer while it lasts: the page's last moves can still be on their way when Windows takes the pointer.
     */
    private pointerDepth(): number | null {
        return this.captionPointer() ?? (this.pointer && this.depthOf(this.pointer));
    }

    /** How far down the pointer is over the window's caption, or null where Windows doesn't have it or the bar isn't there. */
    private captionPointer(): number | null {
        const frame = this.source.shell?.frame;
        const isThere = this.tracksCaption && frame?.captionHovered;
        const fraction = isThere ? (frame.captionPointerFractionY ?? -1) : -1;
        return fraction >= 0 ? fraction * innerHeight : null;
    }

    /** Whether the shell says the pointer left the caption over the window's top, which the page's events can't tell. */
    private isAbove(): boolean {
        return this.tracksCaption && this.source.shell?.frame.captionLeftAbove === true;
    }

    /** How far in from the bar's edge `point` is, below zero past it. */
    private depthOf(point: Point): number {
        return this.source.edge.isSide
            ? EdgeReveal.depth(point.x, innerWidth, this.source.edge.inward.x)
            : EdgeReveal.depth(point.y, innerHeight, this.source.edge.inward.y);
    }

    /** Whether `point` is within the ends of the bar's edge. */
    private isAlong(point: Point): boolean {
        const [at, length] = this.source.edge.isSide ? [point.y, innerHeight] : [point.x, innerWidth];
        return at >= -SidebarSlotModel.edgeSlack && at <= length + SidebarSlotModel.edgeSlack;
    }

    private static isInWindow({ x, y }: Point): boolean {
        return x >= 0 && x < innerWidth && y >= 0 && y < innerHeight;
    }

    /** How far `at` is into `length`, counted from the end `inward` leads away from. */
    private static depth(at: number, length: number, inward: number): number {
        return inward > 0 ? at : length - at;
    }

    // #endregion

    // #region Actions - Following

    private follow(): () => void {
        const { shell } = this.source;
        const { tracksCaption } = this;
        const listening = new AbortController();
        this.wasAbove = this.isAbove();
        const options = { signal: listening.signal, capture: true };
        if (tracksCaption) void shell?.trackCaptionPointer(true).catch(() => undefined);
        const stopFrame = shell?.subscribeFrame(() => this.frameChanged());
        window.addEventListener("pointermove", (event) => this.moved(event), options);
        window.addEventListener("click", (event) => this.clicked(event), options);
        window.addEventListener("focusin", (event) => this.pressedPage(event), options);
        document.documentElement.addEventListener("mouseleave", (event) => this.leftWindow(event), options);
        return () => {
            listening.abort();
            stopFrame?.();
            if (tracksCaption) void shell?.trackCaptionPointer(false).catch(() => undefined);
            if (this.retreating !== null) cancelAnimationFrame(this.retreating);
            this.retreating = null;
            this.dismiss(false);
        };
    }

    private frameChanged(): void {
        const frame = this.source.shell?.frame;
        if (!frame?.active) {
            this.forgetReach();
            this.isHeld = false;
            this.isPast = false;
            this.pointer = null;
        }
        // Windows has the pointer while it is over the caption, so where the interface last saw it is old.
        if (frame?.captionHovered) {
            this.pointer = null;
            this.isPast = false;
        }
        this.followCaption();
        this.followAbove();
        this.retreatSoon();
    }

    /** The caption's reports start the reveal too: Windows keeps the pointer to itself over the rows that size the window from its top. */
    private followCaption(): void {
        const isAtEdge = this.isAtEdge();
        const isCaption = this.captionPointer() !== null;
        if (isCaption && isAtEdge) this.reach();
        if (this.reachesByCaption && !isAtEdge) this.forgetReach();
        this.reachesByCaption = isCaption && isAtEdge && this.reaching !== undefined;
    }

    /** A pointer that leaves over the window's top brings the bar out as one the interface sees leave does, once. */
    private followAbove(): void {
        const isAbove = this.isAbove();
        if (isAbove && !this.wasAbove && this.isActive()) this.show();
        this.wasAbove = isAbove;
    }

    /**
     * A page takes the press that closes a menu or popover of the bar, and the keyboard with it. The interface last
     * saw the pointer somewhere else, so it forgets where, and the bar goes before the press is let go.
     */
    private pressedPage(event: FocusEvent): void {
        if (!(event.target instanceof HTMLEmbedElement) || !this.revealed || !this.source.showsMenu) return;
        this.pointer = null;
        this.isPast = false;
        this.isHeld = false;
        this.isPressedPast = true;
    }

    private moved(event: PointerEvent): void {
        this.isPressedPast = false;
        this.pointer = { x: event.clientX, y: event.clientY };
        this.isPast = false;
        this.forgetCorner();
        if (!this.isAtEdge()) this.forgetReach();
        this.retreatSoon();
    }

    /** A click outside the bar lets go of one the person held out; one meant for the page gives it the keyboard. */
    private clicked(event: MouseEvent): void {
        const { target } = event;
        if (!this.isHeld || !(target instanceof Element) || this.element?.contains(target)) return;
        this.dismiss(this.tracksRetreat && target.matches(".page-columns"));
    }

    private leftWindow(event: MouseEvent): void {
        const point = { x: event.clientX, y: event.clientY };
        const depth = this.depthOf(point);
        // Windows takes the pointer over the caption, which the interface hears as leaving the window from inside
        // it. Once a report of the caption came, a leave with no move since is old, and nothing would end it.
        const isTaken = this.pointer !== null && this.captionPointer() === null && EdgeReveal.isInWindow(point);
        this.pointer = isTaken ? point : null;
        this.isPast = depth < 0 && this.isAlong(point);
        // Leaving the page for the bar's edge is heard here too, after the edge heard the pointer come.
        const isInEdge = EdgeReveal.isInWindow(point) && depth <= this.reachDepth;
        if (!isInEdge && !this.isAtEdge()) this.forgetReach();
        if (this.tracksCaption && (point.x < 0 || point.x >= innerWidth)) this.awaitCorner();
        if (this.isPast && this.isActive()) this.show();
        else this.retreatSoon();
    }

    // #endregion
}
