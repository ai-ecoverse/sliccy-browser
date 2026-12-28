import {
    DesignSpacing,
    type Intent,
    MoveSiteControlTopAction,
    PlaceSiteControlTopAction,
    RemoveSiteControlTopAction,
    ResetSiteControlTopActions,
    type SiteControlAction,
    type SiteControlActionReading,
    SiteControlLabel,
    type SiteControlsContent,
    type StripAim,
    StripKind,
} from "@crest/contracts";

import { LiftDistance } from "../../core/LiftDistance";
import { SpecialKey } from "../../core/SpecialKey";
import { type CarriedStrip, StripDrag, type StripPress } from "../../core/StripDrag.svelte";
import type { Session } from "../../Session";

// #region Types

interface ActionStripSource {
    readonly content: SiteControlsContent | null;
    readonly element: HTMLElement | undefined;
    readonly editing: boolean;
}

interface ActionPress extends StripPress {
    readonly item: SiteControlActionReading;
}

// #endregion

/** The row and drag shared by the root and SiteControlsActionSlots. */
export class SiteControlActionStrip implements CarriedStrip<ActionPress> {
    // #region Variables

    private readonly view: ActionStripSource;

    public readonly session: Session;
    public readonly kind = StripKind.siteActions;
    public readonly reach = DesignSpacing.medium.points;
    public readonly drag: StripDrag<ActionPress>;

    public selectedSlot = $state(0);

    public get slots(): readonly (SiteControlActionReading | null)[] {
        const content = this.view.content;
        if (!content) return [];
        const actions = content.actions;
        if (!this.view.editing) return actions;
        return Array.from({ length: content.navigation.actionList.maximumSlots }, (_, index) => actions[index] ?? null);
    }

    public get contents(): string | null {
        return this.view.content?.actions.map((item) => item.action.name).join(" ") ?? null;
    }

    public get canRemove(): boolean {
        return (this.view.content?.actions.length ?? 0) > 1;
    }

    // #endregion

    // #region Constructors

    public constructor(session: Session, view: ActionStripSource) {
        this.session = session;
        this.view = view;
        this.drag = new StripDrag(this, LiftDistance.around(4));
    }

    // #endregion

    // #region Actions - Editing

    public choiceName(item: SiteControlActionReading, rank: number): string {
        const place = SiteControlLabel.putInSlot.text
            .replace("%@", item.title)
            .replace("%@", String(this.selectedSlot + 1));
        return rank ? `${place}. ${SiteControlLabel.inSlot.text.replace("%@", String(rank))}` : place;
    }

    public rank(action: SiteControlAction): number {
        return (this.view.content?.actions.findIndex((item) => item.action === action) ?? -1) + 1;
    }

    public select(index: number): void {
        this.selectedSlot = index;
    }

    public replace(action: SiteControlAction, event: MouseEvent): void {
        if (this.drag.pointer.activates(event)) void this.place(action);
    }

    public reset(): void {
        this.selectedSlot = 0;
        void this.send(ResetSiteControlTopActions());
    }

    public remove(action: SiteControlAction): Promise<boolean> {
        this.selectedSlot = Math.min(this.selectedSlot, Math.max(0, (this.view.content?.actions.length ?? 1) - 2));
        return this.send(RemoveSiteControlTopAction({ action }));
    }

    /** Arrow keys reorder in the editor. Choosing a slot and action also works with Tab and Enter. */
    public keyDown(event: KeyboardEvent, item: SiteControlActionReading | null, index: number): void {
        if (!this.view.editing || !item || event.defaultPrevented) return;
        const right = SpecialKey.rightArrow.matches(event);
        const left = SpecialKey.leftArrow.matches(event);
        if (!right && !left) return;
        const rtl = this.view.element?.matches(":dir(rtl)");
        const next = index + (right === !rtl ? 1 : -1);
        if (!this.view.content?.actions[next]) return;
        event.preventDefault();
        this.select(next);
        void this.send(MoveSiteControlTopAction({ action: item.action, index: next }));
    }

    private async place(action: SiteControlAction): Promise<void> {
        const slot = this.selectedSlot;
        if (!(await this.send(PlaceSiteControlTopAction({ action, slot })))) return;
        const count = this.view.content?.actions.length ?? 0;
        const max = this.view.content?.navigation.actionList.maximumSlots ?? 0;
        this.selectedSlot = slot + 1 < Math.min(Math.max(count, slot + 1) + 1, max) ? slot + 1 : 0;
    }

    private send(intent: Intent): Promise<boolean> {
        return this.session.core.sendQuietly(intent);
    }

    // #endregion

    // #region Actions - Dragging

    /**
     * Takes a press on `item`: on its tile in the place `tile` of the row, or
     * for null in the editor's list, on top already or not.
     */
    public begin(
        event: PointerEvent & { currentTarget: HTMLElement },
        item: SiteControlActionReading,
        tile: number | null = null,
    ): void {
        const strips = "[data-site-strip]";
        const origin = this.view.element;
        const strip = event.currentTarget.closest(strips) ?? origin?.querySelector(strips);
        const rank = this.rank(item.action);
        const press = origin &&
            strip && {
                origin,
                places: [...strip.querySelectorAll<HTMLElement>("[data-site-slot]")],
                slot: tile ?? (rank ? rank - 1 : null),
                isBroughtIn: tile === null,
                item,
            };
        this.drag.begin(event, press ?? null);
    }

    public async land({ item }: ActionPress, { index }: StripAim): Promise<boolean> {
        const { action } = item;
        return index === null ? this.remove(action) : this.send(MoveSiteControlTopAction({ action, index }));
    }

    // #endregion
}
