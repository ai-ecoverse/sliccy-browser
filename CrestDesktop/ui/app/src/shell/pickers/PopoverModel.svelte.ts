import { type Snippet, untrack } from "svelte";

import { entranceScale, motion } from "@crest/design";

import type { PresenceOptions } from "../../animation/MotionTypes";
import { Timed } from "../../animation/Timed";
import { SpecialKey } from "../../core/SpecialKey";
import { PaletteMorph } from "../../palette/PaletteMorph.svelte";
import { Portal } from "../../Portal";
import { SurfaceFocus } from "../SurfaceFocus";
import { PopoverEdge } from "./PopoverEdge";
import type { PopoverArrow, PopoverPlacement } from "./PopoverSide";

// #region Types

/** The anchor, contents and dismissal action furnished by the presenting surface. */
export interface PopoverProps {
    readonly anchor: DOMRect;
    readonly label: string;
    readonly children?: Snippet;
    readonly edge?: string;
    readonly ignore?: Element | null;
    readonly className?: string;
    /** What gets the keyboard as it opens, rather than the panel. */
    readonly initialFocus?: string;
    onClose(): void;
}

// #endregion

/** Measures and dismisses a floating panel in the window, as the Mac's crestPopover does. */
export class PopoverModel {
    // #region Static Variables

    /** The popovers that are open, one of which can hang from a control in another. */
    private static readonly open = new Set<PopoverModel>();

    /** The anchored appearance shared by popovers whose native timing is system-owned. */
    public static get presence(): PresenceOptions {
        return {
            pose: { opacity: 0, scale: entranceScale },
            timing: Timed.reducesMotion() ? motion.hover : motion.floatingPane,
        };
    }

    /** The reset control in BrowserIconPickerHeader comes and goes on the collection spring. */
    public static get resetPresence(): PresenceOptions {
        return {
            pose: { opacity: 0, scale: entranceScale },
            timing: Timed.reducesMotion() ? { duration: 0 } : motion.collection,
        };
    }

    // #endregion

    // #region Variables

    private readonly presentation: PopoverProps;
    private readonly edge: PopoverEdge;

    /** The popover's current DOM element. */
    public panel: HTMLDivElement | undefined;

    /** The measured panel position in the window. */
    public place: PopoverPlacement;

    /** The arrow, where the popover hangs from its anchor. */
    public readonly arrow: PopoverArrow | null;

    /** Mounts the popover above window chrome and clipping. */
    public readonly mount: ReturnType<typeof Portal.to>;

    public get presence(): PresenceOptions {
        return PopoverModel.presence;
    }

    // #endregion

    // #region Constructors

    /** Arranges the panel around the presentation's anchor and listens while it is open. */
    public constructor(presentation: PopoverProps) {
        this.presentation = presentation;
        this.panel = $state<HTMLDivElement>();
        this.place = $state.raw<PopoverPlacement>({ left: 0, top: 0 });
        this.edge = $derived(PopoverEdge.named(this.presentation.edge));
        this.arrow = $derived.by(() => {
            const { side, along } = this.place;
            return side && along !== undefined
                ? side.arrow(along, this.panel?.offsetWidth ?? 0, this.panel?.offsetHeight ?? 0)
                : null;
        });
        this.mount = (panel) =>
            Portal.to(
                () =>
                    panel.closest(".setup-window")?.querySelector(":scope > .setup-overlays") ??
                    document.querySelector(".browser-window") ??
                    document.body,
            )(panel);
        $effect(() => this.align());
        $effect(() => this.listen());
        const palette = PaletteMorph.withinWindow();
        $effect(() => {
            // The palette would open under the popover.
            if (palette?.overlayPresent) untrack(() => this.presentation.onClose());
        });
    }

    // #endregion

    // #region Actions - Placement

    private align(): (() => void) | undefined {
        const panel = this.panel;
        const anchor = this.presentation.anchor;
        const edge = this.edge;
        if (!panel) return;
        const place = (): void => {
            this.place = edge.place(anchor, panel);
        };
        place();
        const observer = new ResizeObserver(place);
        observer.observe(panel);
        window.addEventListener("resize", place);
        return () => {
            observer.disconnect();
            window.removeEventListener("resize", place);
        };
    }

    // #endregion

    // #region Actions - Dismissing

    /** Whether `target` is in this popover, or in one that hangs from a control in it. */
    private holds(target: Node): boolean {
        if (this.panel?.contains(target)) return true;
        return [...PopoverModel.open].some((other) => {
            const { ignore } = other.presentation;
            return other !== this && ignore && this.panel?.contains(ignore) && other.holds(target);
        });
    }

    private listen(): () => void {
        const close = this.presentation.onClose;
        const ignore = this.presentation.ignore;
        const away = (event: PointerEvent): void => {
            if (!this.panel || this.panel.inert) return;
            if (event.target instanceof Node && (this.holds(event.target) || ignore?.contains(event.target))) return;
            close();
        };
        const escape = (event: KeyboardEvent): void => {
            if (
                event.defaultPrevented ||
                !SpecialKey.escape.matches(event) ||
                !this.panel ||
                this.panel.inert ||
                !SurfaceFocus.isFront(this.panel)
            )
                return;
            event.preventDefault();
            event.stopPropagation();
            close();
        };
        PopoverModel.open.add(this);
        window.addEventListener("pointerdown", away, true);
        window.addEventListener("keydown", escape);
        return () => {
            PopoverModel.open.delete(this);
            window.removeEventListener("pointerdown", away, true);
            window.removeEventListener("keydown", escape);
        };
    }

    // #endregion
}
