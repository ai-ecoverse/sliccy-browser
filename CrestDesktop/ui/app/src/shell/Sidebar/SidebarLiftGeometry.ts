import type { LayoutFrame } from "@crest/contracts";
import { motion } from "@crest/design";

import { SpringAnimation } from "../../animation/SpringAnimation";
import { SidebarLiftAxis } from "./SidebarLiftAxis";
import { SidebarLiftReach } from "./SidebarLiftReach";

/** Measures the drawn rows of the sidebar, and moves them aside for a lift. */
export class SidebarLiftGeometry {
    // #region Static Variables

    private static readonly movingRows = ".sidebar-row, .split-card, .current-tabs-divider, .practice-saved-caption";
    private static readonly gaps = new WeakMap<HTMLElement, SpringAnimation>();
    private static readonly listRows =
        ":scope > [data-row], :scope > .sidebar-outline > [data-row], :scope > .sidebar-outline > .folder-section > [data-row]";

    // #endregion

    // #region Actions - Geometry

    /**
     * Where the outermost moving rows are laid out, excluding scroll and the
     * translate that makes room for a lift.
     */
    public static layoutOf(page: Element | null | undefined): Map<HTMLElement, DOMRect> {
        const laid = new Map<HTMLElement, DOMRect>();
        for (const element of page?.querySelectorAll<HTMLElement>(SidebarLiftGeometry.movingRows) ?? []) {
            if (element.offsetParent === null || element.parentElement?.closest(SidebarLiftGeometry.movingRows))
                continue;
            laid.set(
                element,
                new DOMRect(element.offsetLeft, element.offsetTop, element.offsetWidth, element.offsetHeight),
            );
        }
        return laid;
    }

    /** Where each outermost moving element of `page` is drawn now: its layout and its shift, as far as the shift has eased. */
    public static drawnOf(page: Element | null | undefined): Map<HTMLElement, DOMRect> {
        const drawn = new Map<HTMLElement, DOMRect>();
        for (const element of SidebarLiftGeometry.layoutOf(page).keys())
            drawn.set(element, element.getBoundingClientRect());
        return drawn;
    }

    /** The drawn row, including a pinned tile or an unwrapped member of a split. */
    public static landedRow(page: Element | null, rowId: string): HTMLElement | null {
        const drawn = `[data-motion-tab="${rowId}"], [data-folder="${rowId}"]`;
        const parts = page ? SidebarLiftReach.partsOf(page) : [];
        const row = parts.flatMap((part) => part.querySelector<HTMLElement>(drawn) ?? [])[0];
        return row?.offsetParent ? row : null;
    }

    /** How far `element` is drawn from its layout now by its translate, eased as far as it has. */
    private static easedShift(element: Element): number {
        return SidebarLiftAxis.of(element).distance(getComputedStyle(element).translate);
    }

    /** How far `element`, or the row it is in, is drawn from where it rests, as far as its shift has eased. */
    private static shiftOf(element: Element): number {
        for (let node: Element | null = element; node; node = node.parentElement) {
            if (!node.matches(SidebarLiftGeometry.movingRows)) continue;
            const shift = SidebarLiftGeometry.easedShift(node);
            if (shift) return shift;
        }
        return 0;
    }

    /** Where `element` stands in the window, as the core reads a frame. */
    public static frameOf(element: Element): LayoutFrame {
        const { x, y, width, height } = element.getBoundingClientRect();
        return { x, y, width, height };
    }

    /** Where `element` rests, the room a lift made taken back out. */
    public static resting(element: Element): DOMRect {
        const box = element.getBoundingClientRect();
        const shift = SidebarLiftGeometry.shiftOf(element);
        return shift ? SidebarLiftAxis.of(element).back(box, shift) : box;
    }

    /** Shifts `element` along its list by `room`, or back, on the drag-source spring. */
    public static shift(element: HTMLElement, room: number): void {
        const axis = SidebarLiftAxis.of(element);
        const value = room ? axis.translate(room) : "";
        if (element.style.translate === value) return;
        const spring = SidebarLiftGeometry.gaps.get(element) ?? new SpringAnimation(element);
        const from = spring.sample();
        const offset = SidebarLiftGeometry.easedShift(element);
        element.style.translate = value;
        SidebarLiftGeometry.gaps.set(element, spring);
        spring.play(motion.dragSource, [offset], [room], ([at]) => ({ translate: axis.translate(at) }), from?.velocity);
    }

    /** Makes room after the list reflows, picking up the gap's current velocity. */
    public static reflow(element: HTMLElement, start: number, room: number): void {
        const axis = SidebarLiftAxis.of(element);
        const spring = SidebarLiftGeometry.gaps.get(element) ?? new SpringAnimation(element);
        const from = spring.sample();
        spring.cancel();
        element.style.translate = room ? axis.translate(room) : "";
        const offset = start - axis.start(element.getBoundingClientRect()) + room;
        SidebarLiftGeometry.gaps.set(element, spring);
        spring.play(motion.dragSource, [offset], [room], ([at]) => ({ translate: axis.translate(at) }), from?.velocity);
    }

    /** The rows that belong directly to the drop list, through its accessible outline. */
    public static rowsOf(list: Element): HTMLElement[] {
        return [...list.querySelectorAll<HTMLElement>(SidebarLiftGeometry.listRows)].filter(
            (row) => row.offsetParent !== null,
        );
    }

    // #endregion
}
