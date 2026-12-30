import { untrack } from "svelte";

import { AimStrip, type CarryPoint, type LayoutFrame, type StripAim, type StripKind } from "@crest/contracts";

import type { CoreConnection } from "../Session";
import { FrameAnswer } from "./FrameAnswer.svelte";
import type { LiftDistance } from "./LiftDistance";
import { PointerDrag, type PointerDragSource, type PointerPlace } from "./PointerDrag.svelte";

// #region Types

/** A press on something a strip can carry, and where the strip's places are drawn. */
export interface StripPress {
    /** What the places and the carried item are measured from. */
    readonly origin: HTMLElement;
    /** The strip's places in order, those it shows empty last. */
    readonly places: readonly HTMLElement[];
    /** The place the item has in the strip, or null for one with none. */
    readonly slot: number | null;
    /** Whether the item is picked up outside the strip, on it already or not. */
    readonly isBroughtIn: boolean;
    /** What holds the pointer as the item goes, where drawing the drag moves what was pressed. */
    readonly holder?: Element;
}

/** A short strip whose items a person carries along it: what it holds, and what it does with one let go. */
export interface CarriedStrip<Press extends StripPress> {
    readonly session: CoreConnection;
    readonly kind: StripKind;
    /** How far beside the strip an item it may lose is still over it. */
    readonly reach?: number;
    /** What the strip shows now, in order, or null while none of it may be carried. A drag is over once it changes. */
    readonly contents: string | null;
    /** Whether an item whose release went unheard lands where it is, rather than going back. */
    readonly landsUnheardRelease?: boolean;
    /** Whether another button pressed during a drag puts the item back, rather than leaving it in hand. */
    readonly otherButtonPutsBack?: boolean;
    /** The item of `press` is lifted. */
    didLift?(press: Press): void;
    /**
     * Does what letting the item of `press` go at `aim` leaves to do, and
     * answers whether the strip's contents are to change by it. The strip then
     * stays as the drag left it until they do.
     */
    land(press: Press, aim: StripAim): Promise<boolean>;
    /** The drag of `press` is over, and the strip draws its contents as they are. */
    didEnd?(press: Press): void;
}

/** The item of `press` as it is drawn while it is carried. */
interface CarriedItem<Press extends StripPress> {
    readonly press: Press;
    /** Where it rests in the strip. */
    readonly rest: LayoutFrame;
    /** Where it stands: under the pointer, or where it lands once let go. */
    readonly frame: LayoutFrame;
}

/** An item lifted from `press`, with the strip as it was measured then. */
interface StripCarry<Press extends StripPress> {
    readonly press: Press;
    readonly contents: string;
    readonly slots: readonly LayoutFrame[];
    /** The size of the item, and where it rests. */
    readonly rest: LayoutFrame;
    readonly bounds: LayoutFrame;
    readonly readsRightToLeft: boolean;
    /** Where the pointer took hold of the item, from its middle. */
    readonly grab: CarryPoint;
    /** Listens for what the strip lies in being scrolled, until the item is let go. */
    readonly scrolling: AbortController;
}

// #endregion

/**
 * An item carried along a short strip, the same for every strip a window
 * reorders by dragging. The item follows the pointer at once, while the core
 * says as it goes where it would land and how the rest make room
 * (`AimStrip`). Letting go lands it by the core's word on where it was let go.
 */
export class StripDrag<Press extends StripPress> implements PointerDragSource {
    // #region Static Variables

    /** How long a strip waits for the contents a drop makes, as `BrowserExtensionTileLiftState` does, in milliseconds. */
    private static readonly contentsWait = 2000;

    // #endregion

    // #region Variables

    private readonly strip: CarriedStrip<Press>;
    private readonly aims: FrameAnswer<AimStrip>;
    private pressed: Press | null = null;
    private carry = $state.raw<StripCarry<Press> | null>(null);
    /** Where the pointer last was in the window, and from what the strip is measured from. */
    private place: PointerPlace = { x: 0, y: 0 };
    private at = $state.raw<CarryPoint>({ x: 0, y: 0 });
    /** Where the pointer was as the item was lifted. */
    private start: CarryPoint = { x: 0, y: 0 };
    private landed = $state(false);
    private expiry: ReturnType<typeof setTimeout> | undefined;

    /** The gesture that carries an item. */
    public readonly pointer: PointerDrag;

    /** Whether an item is carried, or let go and waiting for the strip's contents to follow. */
    public get isCarrying(): boolean {
        return this.carry !== null;
    }

    /** Whether items glide to where they stand, rather than being there at once as what a drop made shows. */
    public get glides(): boolean {
        return !this.landed;
    }

    /** The place the carried item would take, its own before the core's first word, or null where it has none. */
    public get index(): number | null {
        const { current } = this.aims;
        return current ? current.index : (this.carry?.press.slot ?? null);
    }

    /** How far the pointer has carried the item, wherever it lands once let go. */
    public get travel(): CarryPoint {
        const { at, start } = this;
        return { x: at.x - start.x, y: at.y - start.y };
    }

    /** The carried item as it is drawn, or null with none, or once letting it go took it out. */
    public get carried(): CarriedItem<Press> | null {
        const { carry, at, landed } = this;
        if (!carry) return null;
        const { press, rest, grab } = carry;
        const under = { ...rest, x: at.x - grab.x - rest.width / 2, y: at.y - grab.y - rest.height / 2 };
        const frame = landed ? this.aims.current?.landing : under;
        return frame ? { press, rest, frame } : null;
    }

    public get landsUnheardRelease(): boolean {
        return this.strip.landsUnheardRelease ?? false;
    }

    public get otherButtonPutsBack(): boolean {
        return this.strip.otherButtonPutsBack ?? false;
    }

    /** What the core is asked as the item goes, with the place it last said. */
    private get question(): AimStrip | null {
        const { carry, at, strip } = this;
        if (!carry) return null;
        const { press, slots, bounds, readsRightToLeft, grab } = carry;
        return AimStrip({
            scene: { kind: strip.kind, slots, bounds, reach: strip.reach ?? 0, readsRightToLeft },
            lifted: press.slot,
            broughtIn: press.isBroughtIn,
            pointer: at,
            grab,
            previous: this.aims.current?.index ?? null,
        });
    }

    // #endregion

    // #region Constructors

    /** Carries the items of `strip`, each lifting once its pointer covers `distance`. */
    public constructor(strip: CarriedStrip<Press>, distance: LiftDistance) {
        this.strip = strip;
        this.aims = new FrameAnswer(strip.session, () => this.question);
        this.pointer = new PointerDrag(this, distance);
        $effect.pre(() => {
            if (this.carry && this.carry.contents !== strip.contents) untrack(() => this.cancel());
        });
        $effect(() => () => this.cancel());
    }

    // #endregion

    // #region Actions - Presenting

    /** Whether the item of the place `slot` is the one carried. */
    public carries(slot: number): boolean {
        return this.carry?.press.slot === slot;
    }

    /**
     * Whether the item of the place `slot` is drawn nowhere in the strip: the
     * carried one, or one with no place left. One brought in that the strip
     * already holds is still there while it is over none.
     */
    public hides(slot: number): boolean {
        const { carry, index } = this;
        if (!carry) return false;
        const { press } = carry;
        if (press.slot === slot) return !press.isBroughtIn || (this.aims.current?.index ?? null) !== null;
        return press.slot === null && index !== null && slot >= index && !this.shift(slot);
    }

    /** How far the item of the place `slot` makes room, as a `translate`, or undefined where it rests. */
    public shift(slot: number): string | undefined {
        const shift = this.aims.current?.shifts.find((entry) => entry.slot === slot);
        if (!this.carry || !shift) return undefined;
        // The core counts from the strip's leading end, and a `translate` from the left.
        return `${this.carry.readsRightToLeft ? -shift.x : shift.x}px ${shift.y}px`;
    }

    // #endregion

    // #region Actions - Dragging

    /** Takes a press on `press`, or one that carries nothing for null. */
    public begin(event: PointerEvent & { currentTarget: HTMLElement }, press: Press | null): void {
        // Any other press leaves the one that is held alone, and one let go until the core says where it lands.
        if (!PointerDrag.takes(event) || this.pointer.isLifted) return;
        // An item that landed waits for the strip to follow, and nothing lifts until it does.
        this.pressed = this.carry ? null : press;
        this.pointer.begin(event);
    }

    public canLift(): boolean {
        return this.pressed !== null && this.strip.contents !== null;
    }

    public lift(pressed: HTMLElement, start: PointerPlace): Element | null {
        const { pressed: press, strip } = this;
        const { contents } = strip;
        if (!press || contents === null) return null;
        const from = press.origin.getBoundingClientRect();
        const slots = press.places.map((place) => StripDrag.rest(place, from));
        const rest = slots[press.slot ?? 0];
        if (!rest) return null;
        const at = { x: start.x - from.left, y: start.y - from.top };
        // One brought in is held by its middle.
        const grab = press.isBroughtIn
            ? { x: 0, y: 0 }
            : { x: at.x - rest.x - rest.width / 2, y: at.y - rest.y - rest.height / 2 };
        const scrolling = new AbortController();
        const readsRightToLeft = press.places[0].matches(":dir(rtl)");
        this.place = start;
        this.at = at;
        this.start = at;
        this.landed = false;
        this.carry = {
            press,
            contents,
            slots,
            rest,
            bounds: StripDrag.around(slots),
            readsRightToLeft,
            grab,
            scrolling,
        };
        // A scroll reaches a capturing listener from any element: the strip moving under a held item.
        window.addEventListener("scroll", () => this.track(), { capture: true, signal: scrolling.signal });
        strip.didLift?.(press);
        return press.holder ?? pressed;
    }

    public follow(place: PointerPlace): void {
        this.place = place;
        this.track();
    }

    public async drop(): Promise<void> {
        const { carry } = this;
        if (!carry) return;
        carry.scrolling.abort();
        const aim = await this.aims.final();
        // Put back while it waited.
        if (this.carry !== carry) return;
        if (aim && (aim.moves || aim.takesOut)) void this.land(carry, aim);
        else this.end();
    }

    public putBack(): void {
        this.end();
    }

    /** Puts back the item carried, if any. */
    public cancel(): void {
        this.pointer.cancel();
        this.end();
    }

    /** Keeps the item under the pointer, over the strip as it lies now. */
    private track(): void {
        const { carry, place } = this;
        if (!carry) return;
        const from = carry.press.origin.getBoundingClientRect();
        this.at = { x: place.x - from.left, y: place.y - from.top };
        this.aims.ask();
    }

    /** Hands the drop to the strip, whose places stay as the drag left them until its contents follow. */
    private async land(carry: StripCarry<Press>, aim: StripAim): Promise<void> {
        this.landed = true;
        let changes = false;
        try {
            changes = await this.strip.land(carry.press, aim);
        } finally {
            if (this.carry === carry) {
                if (changes) this.expiry = setTimeout(() => this.returnHome(), StripDrag.contentsWait);
                else this.returnHome();
            }
        }
    }

    /** Ends a drag whose drop changed nothing, the strip's items gliding back. */
    private returnHome(): void {
        this.landed = false;
        this.end();
    }

    private end(): void {
        const { carry } = this;
        if (!carry) return;
        carry.scrolling.abort();
        clearTimeout(this.expiry);
        this.carry = null;
        this.aims.end();
        this.strip.didEnd?.(carry.press);
    }

    // #endregion

    // #region Actions - Measuring

    /** Where `place` rests, from the top left of `from`, whatever way it still glides there. */
    private static rest(place: HTMLElement, from: DOMRect): LayoutFrame {
        const frame = place.getBoundingClientRect();
        const [across, down] = getComputedStyle(place).translate.split(" ").map(Number.parseFloat);
        // Places in one line keep one height above, which a glide's fractions would tell apart.
        const settled = (at: number, glide: number | undefined): number => Math.round((at - (glide || 0)) * 100) / 100;
        return {
            x: settled(frame.left - from.left, across),
            y: settled(frame.top - from.top, down),
            width: frame.width,
            height: frame.height,
        };
    }

    /** The bounds `slots` share. */
    private static around(slots: readonly LayoutFrame[]): LayoutFrame {
        const x = Math.min(...slots.map((slot) => slot.x));
        const y = Math.min(...slots.map((slot) => slot.y));
        return {
            x,
            y,
            width: Math.max(...slots.map((slot) => slot.x + slot.width)) - x,
            height: Math.max(...slots.map((slot) => slot.y + slot.height)) - y,
        };
    }

    // #endregion
}
