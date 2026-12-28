import { tick } from "svelte";

import { type StripAim, StripKind } from "@crest/contracts";

import { LiftDistance } from "../core/LiftDistance";
import { type CarriedStrip, StripDrag, type StripPress } from "../core/StripDrag.svelte";
import type { Session } from "../Session";
import { PointerHold } from "./PointerHold";
import type { SpaceCards } from "./SpaceCards";
import type { WindowSplitColumns } from "./WindowSplitColumns";

// #region Types

/** Whether the current Space's row may pick up split cards. */
export interface SplitCardDragContext {
    readonly spaceId: string;
    readonly enabled: boolean;
}

/** The row of cards a window draws for a Space. */
interface SplitCardRow {
    /** Whose cards may be picked up now, or undefined while none may. */
    readonly carrying: SplitCardDragContext | undefined;
    readonly cards: SpaceCards;
    /** The room the cards share. */
    readonly memberRowWidth: number;
}

interface CardPress extends StripPress {
    readonly slot: number;
    readonly spaceId: string;
    readonly cards: SpaceCards;
}

// #endregion

/**
 * Carries a Split View card along its row, as the Mac's `BrowserSplitCardLift`:
 * wherever it is let go it keeps the place it last had. The real page surfaces
 * stay mounted while it moves.
 */
export class SplitCardDrag implements CarriedStrip<CardPress> {
    // #region Static Variables

    private static readonly mouse = "mouse";
    private static readonly column = ".page-column[data-tab-id]";
    private static readonly grip = ".split-card-grip";

    // #endregion

    // #region Variables

    private readonly split: WindowSplitColumns;
    private readonly row: SplitCardRow;
    private release: (() => void) | null = null;

    public readonly session: Session;
    public readonly kind = StripKind.splitCards;
    /** As the Mac's `BrowserSplitCardPointerObserverView` ends a carry. */
    public readonly otherButtonPutsBack = true;
    public readonly strip: StripDrag<CardPress>;

    public get active(): boolean {
        return this.strip.isCarrying;
    }

    /** The slot the neighbours are making room for during this drag. */
    public get gapIndex(): number | null {
        return this.active ? this.strip.index : null;
    }

    public get contents(): string | null {
        const { carrying, cards, memberRowWidth } = this.row;
        if (!carrying?.enabled || !cards.groupId) return null;
        return [carrying.spaceId, cards.groupId, memberRowWidth, ...cards.shares, ...cards.tabIds].join(" ");
    }

    // #endregion

    // #region Constructors

    /** Carries the cards of `row`, whose order `split` changes. */
    public constructor(split: WindowSplitColumns, row: SplitCardRow) {
        this.session = split.session;
        this.split = split;
        this.row = row;
        // A card lifts as it is pressed: the grip and the shortcut's modifiers ask for nothing else.
        this.strip = new StripDrag(this, LiftDistance.around(0));
    }

    // #endregion

    // #region Actions - Dragging

    /** Claims a grip press or the split shortcut's modifiers on shell-owned card chrome. */
    public begin(event: PointerEvent & { currentTarget: HTMLElement }): void {
        const press = this.press(event);
        if (!press) return;
        this.strip.begin(event, press);
        if (!this.active) return;
        event.preventDefault();
        event.stopPropagation();
    }

    public didLift({ origin }: CardPress): void {
        const letGo = PointerHold.shared.take();
        const focused = document.activeElement;
        origin.focus({ preventScroll: true });
        this.release = () => {
            letGo();
            void tick().then(() => {
                if (document.activeElement === origin && focused instanceof HTMLElement && focused.isConnected)
                    focused.focus({ preventScroll: true });
            });
        };
    }

    public async land({ spaceId, cards, slot }: CardPress, { index }: StripAim): Promise<boolean> {
        await this.split.move(spaceId, cards, cards.tabIds[slot], index ?? slot);
        return false;
    }

    public didEnd(): void {
        this.release?.();
        this.release = null;
    }

    /** The card `event` picks up, or null for a press that is the card's own. */
    private press(event: PointerEvent & { currentTarget: HTMLElement }): CardPress | null {
        const { carrying, cards } = this.row;
        const { currentTarget: origin, target } = event;
        if (
            !carrying ||
            this.contents === null ||
            cards.tabIds.length < 2 ||
            PointerHold.shared.isHeld ||
            !event.isTrusted ||
            event.button !== 0 ||
            event.pointerType !== SplitCardDrag.mouse ||
            event.altKey ||
            event.metaKey ||
            !(target instanceof Element)
        )
            return null;
        const isModified = event.ctrlKey && event.shiftKey;
        if (!isModified && (event.ctrlKey || event.shiftKey || !target.closest(SplitCardDrag.grip))) return null;
        const places = [...origin.querySelectorAll<HTMLElement>(`:scope > ${SplitCardDrag.column}`)].filter(
            (card) => !card.inert && cards.tabIds.includes(card.dataset.tabId ?? ""),
        );
        const slot = places.findIndex((card) => card === target.closest(SplitCardDrag.column));
        if (slot < 0 || places.length !== cards.tabIds.length || places[slot].dataset.tabId !== cards.tabIds[slot])
            return null;
        if (!this.split.prepareMove()) return null;
        return { origin, places, slot, isBroughtIn: false, spaceId: carrying.spaceId, cards };
    }

    // #endregion

    // #region Actions - Layout

    /** The lifted card follows the pointer on top of the other columns. */
    public carries(index: number): boolean {
        return this.strip.carries(index);
    }

    /** Keep the carried card's slot in the row and open the destination visually. */
    public translation(index: number): string | undefined {
        const { travel } = this.strip;
        return this.carries(index) ? `${travel.x}px ${travel.y}px` : this.strip.shift(index);
    }

    // #endregion
}
