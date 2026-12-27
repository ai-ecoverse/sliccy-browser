import { AimSpaceCard, type SpaceCardAim } from "@crest/contracts";
import { motion } from "@crest/design";

import { FrameAnswer } from "../../core/FrameAnswer.svelte";
import { LiftDistance } from "../../core/LiftDistance";
import { PointerDrag, type PointerDragSource, type PointerPlace } from "../../core/PointerDrag.svelte";
import type { Session } from "../../Session";
import { SpaceBoardMetrics } from "./SpaceBoardMetrics";
import { SpaceBoardPace } from "./SpaceBoardPace";

// #region Types

/** The board a card is carried along: how it lies now, and what it does with a card let go. */
export interface CarryingBoard {
    readonly session: Session;
    /** The groups of the Spaces the board shows, in order, each primary first. */
    readonly groups: readonly (readonly string[])[];
    /** How far apart one card's place is from the next's. */
    readonly stride: number;
    /** How far the board is scrolled. */
    readonly scroll: number;
    /** Whether a card may be picked up now. */
    readonly carriesCards: boolean;
    /** Does what letting the card of `spaceId` go at `landing` leaves to do. */
    land(spaceId: string, landing: SpaceCardAim): void;
}

/** The card picked up, and where the pointer and the board stood then. */
interface SpaceBoardCarry {
    readonly spaceId: string;
    readonly startX: number;
    readonly startScroll: number;
}

// #endregion

/**
 * A Space's card carried along the Space manager's board, as the Mac's
 * `BrowserSpaceBoardDrag`. The card follows the pointer at once, the board's
 * scrolling included, while the core says as it goes which cards go along,
 * where they would land and whether they hold to their group (`AimSpaceCard`).
 * Letting go lands the card by the core's word on where it was let go. Tabs
 * and folders drag with the sidebar's own lift, card to card.
 */
export class SpaceBoardDrag implements PointerDragSource {
    // #region Variables

    private readonly board: CarryingBoard;
    private readonly aims: FrameAnswer<AimSpaceCard>;
    private carry = $state.raw<SpaceBoardCarry | null>(null);
    /** How many cards' places the pointer has carried the card toward the board's end. */
    private travel = $state(0);
    /** The cards let go a moment ago, which stay above the others until they lie in their places. */
    private settling = $state.raw<ReadonlySet<string>>(new Set());
    private settled: ReturnType<typeof setTimeout> | undefined;

    /** The press on a card itself, which carries it once it moves farther than a row's lift. */
    private readonly card: PointerDrag;
    /** The press on a card's grabber, which picks the card up at once. */
    private readonly grabber: PointerDrag;

    /** Where the pointer is across the window while the carried card follows it, or null, as once it let go. */
    public location: number | null = null;

    /** Whether a card is carried, or let go and waiting for the core's last word. */
    public get isCarrying(): boolean {
        return this.carry !== null;
    }

    // What the core says is compared by value, so an answer that changes nothing draws nothing again.
    private readonly carriedKey = $derived.by(
        () => this.aims.current?.carried.join(" ") ?? this.carry?.spaceId ?? null,
    );
    private readonly orderKey = $derived.by(() => this.aims.current?.order.join(" ") ?? null);

    /** The Spaces whose cards are carried together, in order: the pressed one alone before the core's first word. */
    public readonly carried = $derived.by(() => this.carriedKey?.split(" ") ?? []);

    /** The order the board lays its cards out in while one is carried, or null before the core's first word. */
    public readonly order = $derived.by(() => this.orderKey?.split(" ") ?? null);

    /** The primary of the group the carried card would join if let go here, or null. */
    public readonly joins = $derived.by(() => this.aims.current?.joins ?? null);

    /** Whether the carried Sub-Space was pulled out of its group. */
    public readonly isOut = $derived.by(() => this.aims.current?.isOut ?? false);

    /** How far a carried Sub-Space is pulled past its group, from 0 to 1, where it comes out. */
    public readonly strain = $derived.by(() => this.aims.current?.strain ?? 0);

    /** What the core is asked as the card goes, with what it last said of its group. */
    private get question(): AimSpaceCard | null {
        const { carry, travel, isOut } = this;
        if (!carry) return null;
        return AimSpaceCard({ workspaceId: this.board.session.workspaceId, spaceId: carry.spaceId, travel, isOut });
    }

    // #endregion

    // #region Constructors

    /** Carries the cards of `board`. */
    public constructor(board: CarryingBoard) {
        this.board = board;
        this.aims = new FrameAnswer(board.session, () => this.question);
        this.card = new PointerDrag(this, LiftDistance.around(SpaceBoardMetrics.cardLiftDistance));
        this.grabber = new PointerDrag(this, LiftDistance.around(SpaceBoardMetrics.grabberLiftDistance));
        $effect(() => () => clearTimeout(this.settled));
    }

    // #endregion

    // #region Actions - Presenting

    /** How far the card of `spaceId` stands from its place in the order the board lays out now, or null when not carried. */
    public offset(spaceId: string): number | null {
        const [first] = this.carried;
        if (first === undefined || !this.carried.includes(spaceId)) return null;
        const moved = this.order ? this.order.indexOf(first) - this.board.groups.flat().indexOf(first) : 0;
        // Pulled past its group a Sub-Space is held back, by as much as the core says; else it is where the pointer is.
        const shown = this.strain > 0 ? this.aims.current?.shownTravel : undefined;
        return ((shown ?? this.travel) - moved) * this.board.stride;
    }

    /** Whether the card of `spaceId` lies above the others: carried, or let go and still settling into its place. */
    public isRaised(spaceId: string): boolean {
        return this.carried.includes(spaceId) || this.settling.has(spaceId);
    }

    // #endregion

    // #region Actions - Dragging

    /** Takes a press on a card, away from its rows and controls. */
    public pressCard(event: PointerEvent & { currentTarget: HTMLElement }): void {
        this.press(this.card, event);
    }

    /** Takes a press on a card's grabber. */
    public pressGrabber(event: PointerEvent & { currentTarget: HTMLElement }): void {
        this.press(this.grabber, event);
    }

    public canLift(): boolean {
        return this.board.carriesCards;
    }

    /** The card keeps the pointer: the window hears it even as the card moves among the others in the document. */
    public lift(pressed: HTMLElement, start: PointerPlace): Element | null {
        const spaceId = pressed.closest<HTMLElement>("[data-space-id]")?.dataset.spaceId;
        if (!spaceId || !this.board.carriesCards) return null;
        this.travel = 0;
        this.carry = { spaceId, startX: start.x, startScroll: this.board.scroll };
        return pressed;
    }

    public follow(place: PointerPlace): void {
        this.location = place.x;
        this.scrolled();
    }

    /** Takes how far the board has scrolled, which carries a card along with it until it is let go. */
    public scrolled(): void {
        const { carry, location, board } = this;
        if (!carry || location === null) return;
        this.travel = (location - carry.startX + board.scroll - carry.startScroll) / board.stride;
        this.aims.ask();
    }

    public async drop(): Promise<void> {
        const { carry } = this;
        if (!carry) return;
        this.location = null;
        const landing = await this.aims.final();
        // Put back while it waited.
        if (this.carry !== carry) return;
        this.settle();
        if (landing?.moves) this.board.land(carry.spaceId, landing);
    }

    public putBack(): void {
        this.settle();
    }

    /** Puts back the card carried, if any, as when the board goes. */
    public cancel(): void {
        this.card.cancel();
        this.grabber.cancel();
    }

    /** Follows the press, unless a card let go still waits to land. */
    private press(pointer: PointerDrag, event: PointerEvent & { currentTarget: HTMLElement }): void {
        if (!this.isCarrying) pointer.begin(event);
    }

    /** Lets go of the cards, which stay above the others until they lie in their places. */
    private settle(): void {
        this.settling = new Set([...this.settling, ...this.carried]);
        this.carry = null;
        this.location = null;
        this.aims.end();
        clearTimeout(this.settled);
        this.settled = setTimeout(() => {
            this.settling = new Set();
        }, SpaceBoardPace.length(motion.collection));
    }

    // #endregion
}
