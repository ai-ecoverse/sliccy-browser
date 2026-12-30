import { CarryMenus } from "./CarryMenus";
import type { LiftDistance } from "./LiftDistance";
import { SpecialKey } from "./SpecialKey";

// #region Types

/** Where the pointer is, in the window's points. */
export interface PointerPlace {
    readonly x: number;
    readonly y: number;
}

/** What a drag moves: it measures, draws and places it, while `PointerDrag` runs the gesture. */
export interface PointerDragSource {
    /**
     * Whether a lifted thing lands where it is when a move comes with the
     * button up, which means the release went unheard, as over a page.
     * Otherwise it goes back.
     */
    readonly landsUnheardRelease?: boolean;
    /** Whether another button pressed while a thing is lifted puts it back. Otherwise it stays in hand. */
    readonly otherButtonPutsBack?: boolean;
    /**
     * Whether the person still uses the window though its interface lost the
     * keyboard, which a page in the window can take. The drag then goes on,
     * and the source cancels it once the window itself goes out of use.
     * Otherwise a lost keyboard puts the thing back.
     */
    staysInUse?(): boolean;
    /** Whether `pressed` can be carried at all. A press that cannot stays a plain click, and its pointer stays free. */
    canLift(pressed: HTMLElement): boolean;
    /**
     * Lifts what `pressed` shows, pressed at `start`, and answers the element
     * that holds the pointer while it travels: `pressed` itself, unless
     * drawing the drag moves or removes it. Null leaves the press a click.
     */
    lift(pressed: HTMLElement, start: PointerPlace): Element | null;
    /** The pointer that carries the lifted thing moved to `place`. */
    follow(place: PointerPlace): void;
    /**
     * The person let go where `follow` last said. A drop that waits, as for
     * the core's last word, answers a promise, and until it settles Escape
     * or leaving the window still puts the thing back.
     */
    drop(): Promise<void> | void;
    /** The drag ended without a drop, so the lifted thing goes back. */
    putBack(): void;
}

interface HeldPress {
    readonly pointerId: number;
    readonly pressed: HTMLElement;
    readonly start: PointerPlace;
    /** Listens to the pointer, until it lets go. */
    readonly pointing: AbortController;
    /** Listens for what puts the lifted thing back, until the drop is done. */
    readonly tracking: AbortController;
    /** The element that holds the pointer now. */
    holder: Element;
    place: PointerPlace;
}

// #endregion

/**
 * One pointer's drag, from the press to the drop, the same for everything the
 * window lets a person carry: a primary press lifts once it moves far enough,
 * the lifted thing follows the pointer wherever it goes, and letting go drops
 * it. Escape, the window losing focus or being hidden, and a pointer the
 * system takes away all put it back, though a source may let a page in the
 * window take the keyboard (`staysInUse`). The click that ends a drag runs nothing.
 * No menu opens while something is lifted. A drag ends with the component that made it.
 */
export class PointerDrag {
    // #region Static Variables

    private static readonly primaryButton = 0;
    /** The primary button in a move's `buttons`. */
    private static readonly primaryHeld = 1;

    // #endregion

    // #region Variables

    private readonly source: PointerDragSource;
    private readonly distance: LiftDistance;
    private readonly menus = new CarryMenus(() => this.lifted);
    private press: HeldPress | null = null;
    private lifted = $state(false);
    private endedDrag = false;

    /** Whether something is lifted now, a drop that still waits included. */
    public get isLifted(): boolean {
        return this.lifted;
    }

    // #endregion

    // #region Constructors

    /** Runs the drags of `source`, each lifting once its pointer covers `distance`. */
    public constructor(source: PointerDragSource, distance: LiftDistance) {
        this.source = source;
        this.distance = distance;
        $effect(() => () => this.cancel());
    }

    // #endregion

    // #region Actions - Pressing

    /** Whether `event` is a press that can start a drag: not a second finger's, nor another button's. */
    public static takes(event: PointerEvent): boolean {
        return event.isPrimary && event.button === PointerDrag.primaryButton;
    }

    /** Takes a primary press, which lifts once it moves far enough. */
    public begin(event: PointerEvent & { currentTarget: HTMLElement }): void {
        if (!PointerDrag.takes(event)) return;
        this.cancel();
        this.endedDrag = false;
        const pressed = event.currentTarget;
        if (!this.source.canLift(pressed)) return;
        const { pointerId } = event;
        const start = { x: event.clientX, y: event.clientY };
        const press: HeldPress = {
            pointerId,
            pressed,
            start,
            pointing: new AbortController(),
            tracking: new AbortController(),
            holder: pressed,
            place: start,
        };
        this.press = press;
        // A page takes the pointer that crosses it, so the pressed element holds it from the start.
        pressed.setPointerCapture(pointerId);
        this.menus.watch();
        this.point(press);
        this.track(press);
        // A press that need not move at all lifts at once.
        this.carry(press, event);
    }

    /** Whether `event` is a click of its own, rather than the end of a drag. A key's always is. */
    public activates(event: UIEvent): boolean {
        return event.detail === 0 || !this.endedDrag;
    }

    private point(press: HeldPress): void {
        const options = { capture: true, signal: press.pointing.signal };
        window.addEventListener("pointermove", (move) => this.move(press, move), options);
        window.addEventListener("pointerup", (release) => this.release(press, release), options);
        window.addEventListener("pointercancel", (loss) => this.lose(press, loss), options);
        window.addEventListener("lostpointercapture", (loss) => this.loseCapture(press, loss), options);
    }

    private track(press: HeldPress): void {
        const options = { capture: true, signal: press.tracking.signal };
        window.addEventListener("keydown", (key) => this.escape(key), options);
        // Only the window's own blur: an element's reaches a capturing listener as focus moves.
        window.addEventListener("blur", () => this.loseKeyboard(), { signal: press.tracking.signal });
        document.addEventListener(
            "visibilitychange",
            () => {
                if (document.hidden) this.cancel();
            },
            options,
        );
    }

    // #endregion

    // #region Actions - Carrying

    private move(press: HeldPress, event: PointerEvent): void {
        if (event.pointerId !== press.pointerId) return;
        // Let go with another button still down, which reaches the window as a move.
        if (event.button === PointerDrag.primaryButton) {
            this.release(press, event);
            return;
        }
        if (!(event.buttons & PointerDrag.primaryHeld)) {
            this.missRelease(press);
            return;
        }
        if (this.lifted && this.source.otherButtonPutsBack && event.buttons !== PointerDrag.primaryHeld) this.cancel();
        else this.carry(press, event);
    }

    /** Lifts what was pressed once the pointer is far enough, and has it follow every move after. */
    private carry(press: HeldPress, event: PointerEvent): void {
        const place = { x: event.clientX, y: event.clientY };
        if (!this.lifted) {
            const { start } = press;
            if (!this.distance.isCovered(place.x - start.x, place.y - start.y)) return;
            const holder = this.source.lift(press.pressed, start);
            if (!holder) {
                this.end(press);
                return;
            }
            this.lifted = true;
            this.hold(press, holder);
        }
        if (place.x === press.place.x && place.y === press.place.y) return;
        press.place = place;
        this.source.follow(place);
    }

    /** Gives the pointer to `holder`, which keeps it whatever the drag draws. */
    private hold(press: HeldPress, holder: Element): void {
        if (holder === press.holder) return;
        press.holder = holder;
        holder.setPointerCapture(press.pointerId);
    }

    // #endregion

    // #region Actions - Ending

    /** Puts back what is lifted, or forgets a press that lifted nothing. */
    public cancel(): void {
        const { press, lifted } = this;
        if (!press) return;
        this.end(press);
        if (lifted) this.source.putBack();
    }

    private release(press: HeldPress, event: PointerEvent): void {
        if (event.pointerId !== press.pointerId) return;
        this.carry(press, event);
        if (this.press !== press) return;
        if (!this.lifted) {
            this.end(press);
            return;
        }
        this.letGo(press);
    }

    /** The release went elsewhere: only what lands wherever it is can say where it was meant to land. */
    private missRelease(press: HeldPress): void {
        if (this.lifted && this.source.landsUnheardRelease) this.letGo(press);
        else this.cancel();
    }

    private letGo(press: HeldPress): void {
        this.endedDrag = true;
        press.pointing.abort();
        void this.drop(press);
    }

    /** Drops what is lifted, and ends the drag once the drop is done. */
    private async drop(press: HeldPress): Promise<void> {
        try {
            await this.source.drop();
        } finally {
            this.end(press);
        }
    }

    private end(press: HeldPress): void {
        if (this.press !== press) return;
        this.press = null;
        this.endedDrag = this.lifted;
        this.lifted = false;
        press.pointing.abort();
        press.tracking.abort();
        this.menus.rest();
        if (press.holder.hasPointerCapture(press.pointerId)) press.holder.releasePointerCapture(press.pointerId);
    }

    private loseKeyboard(): void {
        if (!this.source.staysInUse?.()) this.cancel();
    }

    private lose(press: HeldPress, event: PointerEvent): void {
        if (event.pointerId === press.pointerId) this.cancel();
    }

    /** A held button still reports to the window, so only a pointer lost with it up ends the drag. */
    private loseCapture(press: HeldPress, event: PointerEvent): void {
        if (event.pointerId === press.pointerId && !(event.buttons & PointerDrag.primaryHeld)) this.missRelease(press);
    }

    /** Escape puts a lifted thing back and does nothing else; without one it is the window's. */
    private escape(event: KeyboardEvent): void {
        if (!this.lifted || !SpecialKey.escape.matches(event)) return;
        event.preventDefault();
        event.stopImmediatePropagation();
        this.cancel();
    }

    // #endregion
}
