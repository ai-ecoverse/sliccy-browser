import { motion } from "@crest/design";

import { SpringAnimation } from "../../animation/SpringAnimation";

// #region Types

/** A selected tab's row or tile at rest, as the sidebar's row motion last measured it. */
export interface SelectedRow {
    readonly tabId: string;
    readonly element: HTMLElement;
    /** Where it rests, without the motion it may be in. */
    readonly bounds: DOMRect;
    /** The list it scrolls in, or null for a pinned tile above it. */
    readonly list: HTMLElement | null;
}

interface ListFrame {
    readonly element: HTMLElement;
    readonly left: number;
    readonly top: number;
    readonly bottom: number;
    readonly scrollTop: number;
}

/** Where the selection lies on a row or a tile, from the corner of the page's pane. */
interface SelectionSeat {
    readonly tabId: string;
    readonly element: HTMLElement;
    readonly x: number;
    readonly y: number;
    readonly width: number;
    readonly height: number;
    readonly cornerRadius: number;
    readonly accent: string;
    readonly list: ListFrame | null;
}

// #endregion

/**
 * The selection on its way from one tab of a Space's page to another, as the
 * Mac's SidebarListSelection and SidebarListSelector: one highlight under the
 * rows' and tiles' content, which takes the shape and look of the row or pinned
 * tile it goes to. At rest the row or tile draws the selection itself, so it
 * scrolls with the list at no cost; the highlight shows only between them.
 */
export class SidebarSelectionMotion {
    // #region Static Variables

    /** The room the highlight's shadow and glow keep where no edge of the list cuts them off. */
    private static readonly spill = 24;
    private static readonly rowAccent = "var(--chrome-accent)";
    /** Marks the row or tile that has yet to take the selection from the highlight. */
    private static readonly arriving = "data-selection-arriving";

    // #endregion

    // #region Variables

    private highlight: HTMLElement | null = null;
    private spring: SpringAnimation | null = null;
    private seat: SelectionSeat | null = null;
    /** The seat the highlight is on its way to, or null while a row or tile draws the selection. */
    private destination: SelectionSeat | null = null;
    private accents: readonly [string, string] = [SidebarSelectionMotion.rowAccent, SidebarSelectionMotion.rowAccent];
    /** Stops hearing the list scroll, which the highlight hears only on its way to a row. */
    private scrolling: AbortController | null = null;

    // #endregion

    // #region Actions - Following

    /** Takes the selection to `row`, the shown tab's in `page`, moving there where it `animates`. */
    public follow(page: Element, row: SelectedRow | null, animates: boolean): void {
        const highlight = page.querySelector<HTMLElement>(".sidebar-selector");
        if (highlight !== this.highlight) {
            this.reset();
            this.highlight = highlight;
            this.spring = highlight && new SpringAnimation(highlight);
        }
        const from = this.seat;
        const to = row && this.seatOf(row);
        this.seat = to;
        if (!from || !to || !animates) {
            this.land();
            return;
        }
        if (from.tabId !== to.tabId) {
            this.move(from, to);
            return;
        }
        const { destination } = this;
        if (!destination) return;
        if (destination.element !== to.element) {
            // A tab that became a tile, or a row, carries its own selection there.
            this.land();
            return;
        }
        if (this.hasMoved(destination, to)) this.move(from, to);
    }

    /** Forgets where the selection lies, so the next row takes it in place. */
    public reset(): void {
        this.land();
        this.seat = null;
    }

    // #endregion

    // #region Actions - Moving

    /** Sends the highlight to `to` from where it shows, keeping its speed, or from the seat it rests in. */
    private move(from: SelectionSeat, to: SelectionSeat): void {
        const { highlight, spring } = this;
        if (!highlight || !spring) return;
        const current = this.destination && spring.sample();
        const start = current?.pose ?? [...this.pose(from), 1];
        // Take the rendered colour on interruption so a burst of picks
        // never nests the previous colour mix inside every new frame.
        const accent = current ? getComputedStyle(highlight).color : from.accent;
        this.land();
        this.accents = [accent, to.accent];
        this.destination = to;
        to.element.setAttribute(SidebarSelectionMotion.arriving, "");
        this.scrolling = new AbortController();
        to.list?.element.addEventListener("scroll", () => this.land(), {
            passive: true,
            signal: this.scrolling.signal,
        });
        highlight.hidden = false;
        spring.play(
            motion.navigation,
            [...start.slice(0, -1), 0],
            [...this.pose(to), 1],
            (pose) => this.keyframe(pose),
            current?.velocity,
            () => this.land(),
        );
    }

    /** Hands the selection to the row or tile it is going to, as it arrives or as the list scrolls that row away. */
    private land(): void {
        const { destination, highlight } = this;
        if (!destination) return;
        this.destination = null;
        this.scrolling?.abort();
        this.spring?.cancel();
        if (highlight) highlight.hidden = true;
        destination.element.removeAttribute(SidebarSelectionMotion.arriving);
    }

    private keyframe([x, y, width, height, radius, pin, top, side, blend]: readonly number[]): Keyframe {
        const share = Math.min(1, Math.max(0, pin));
        const { spill } = SidebarSelectionMotion;
        return {
            transform: `translate(${x}px, ${y}px)`,
            width: `${width}px`,
            height: `${height}px`,
            borderRadius: `${Math.max(0, radius)}px`,
            clipPath: `inset(${top}px ${-side}px ${-spill}px)`,
            // One look shows whole until the other does, so nothing shows through between them.
            "--selector-row": Math.min(1, (1 - share) * 2),
            "--selector-pin": Math.min(1, share * 2),
            color: this.accent(blend),
        };
    }

    private accent(blend: number): string {
        const [from, to] = this.accents;
        if (from === to) return to;
        return `color-mix(in srgb, ${from}, ${to} ${Math.min(1, Math.max(0, blend)) * 100}%)`;
    }

    // #endregion

    // #region Actions - Reading

    private seatOf({ tabId, element, bounds, list }: SelectedRow): SelectionSeat {
        const pane = this.highlight?.parentElement?.getBoundingClientRect() ?? new DOMRect();
        const listBounds = list?.getBoundingClientRect();
        const ring = element.querySelector<HTMLElement>(".pin-ring");
        return {
            tabId,
            element,
            x: bounds.x - pane.x,
            y: bounds.y - pane.y,
            width: bounds.width,
            height: bounds.height,
            cornerRadius: parseFloat(getComputedStyle(element).borderTopLeftRadius) || 0,
            accent: ring?.style.getPropertyValue("--pin-accent") || SidebarSelectionMotion.rowAccent,
            list:
                list && listBounds
                    ? {
                          element: list,
                          left: listBounds.left - pane.x,
                          top: listBounds.top - pane.y,
                          bottom: listBounds.bottom - pane.y,
                          scrollTop: list.scrollTop,
                      }
                    : null,
        };
    }

    /**
     * The highlight over a seat as its list is scrolled now: its place, size
     * and corners, how much of a pinned tile it is, and how far the list's
     * edges cut into its top and stand off its sides. A row out of view puts it
     * just past the edge the row went by.
     */
    private pose({ x, y, width, height, cornerRadius, list }: SelectionSeat): readonly number[] {
        const { spill } = SidebarSelectionMotion;
        if (!list) return [x, y, width, height, cornerRadius, 1, -spill, spill];
        const shown = Math.min(Math.max(y + list.scrollTop - list.element.scrollTop, list.top - height), list.bottom);
        return [x, shown, width, height, cornerRadius, 0, list.top - shown, x - list.left];
    }

    private hasMoved(from: SelectionSeat, to: SelectionSeat): boolean {
        return (
            Math.abs(from.x - to.x) > 0.5 ||
            Math.abs(from.y - to.y) > 0.5 ||
            Math.abs(from.width - to.width) > 0.5 ||
            Math.abs(from.height - to.height) > 0.5
        );
    }

    // #endregion
}
