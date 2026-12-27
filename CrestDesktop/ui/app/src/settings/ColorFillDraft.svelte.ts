import { untrack } from "svelte";

import {
    AddFillColor,
    type BrandColor,
    BrandColorStatics,
    type ColorFill,
    ColorFillStatics,
    EditedFillDraft,
    type FillDraft,
    type FillEdit,
    FollowFill,
    MoveFillColor,
    RemoveFillColor,
    type SpectrumHue,
} from "@crest/contracts";
import { CoreRejection, type CrestCore } from "@crest/core-client";

import { FrameAnswer } from "../core/FrameAnswer.svelte";
import type { CoreConnection } from "../Session";
import { ColorWheelPoint } from "../spaces/ColorWheelPoint";
import { metrics } from "./color-popover";
import type { EditedFill } from "./SpaceAppearance/EditedFill";

/**
 * The color popover's copy of the fill its well holds, as the core's
 * `FillDraft` keeps one. The core makes every change to its colors
 * (`EditedFillDraft`): it adds one, takes one out, and turns the linked ones
 * with the one that moves. The color under the pointer never waits for it,
 * so while one moves only the rest come from the core's latest answer. It
 * opens on the fill as the core says a popover edits it
 * (`DrawnFill.straight`), every gradient running straight.
 *
 * The copy reaches the well at most `commitInterval` apart, and further
 * apart while the window is still drawing the last one; `flush` hands over
 * what is pending at once, as the popover closes. A fill the well takes from
 * elsewhere replaces the copy only once nothing of the copy's own is on its
 * way, so a change arriving while the person drags never moves the handle
 * under the pointer. Construct it while a component initializes.
 */
export class ColorFillDraft {
    // #region Static Variables

    /** How far apart two numbers may be and still be the same number, as each platform keeps them. */
    private static readonly sameNumber = 1e-9;

    // #endregion

    // #region Variables

    private readonly core: CrestCore;
    private readonly well: EditedFill;
    /** The core's answers for the color that moves, each worked out from the copy as it began to. */
    private readonly moved: FrameAnswer<EditedFillDraft>;
    /** The copy but for the color that moves. */
    private base: FillDraft;
    /** The color that moves, where it is now, or null while none has since the copy last changed. */
    private moving = $state.raw<MoveFillColor | null>(null);
    /** The changes the core is still making, one after another. */
    private edits: Promise<unknown> = Promise.resolve();
    /** The fill the well last had from the copy, or the copy from it. */
    private handed: ColorFill;
    private pending: number | null = null;
    private pace: number = metrics.commitInterval;
    private selected = $state(0);
    private springing = $state(false);
    private linked = $state(true);

    /** The copy as it stands. */
    public get fill(): ColorFill {
        return this.draft.fill;
    }

    /** Each color's identity, in order, which its handle is keyed by. */
    public get ids(): readonly number[] {
        return this.draft.stops.map((stop) => stop.key);
    }

    /** The copy with the color that moves where it is now, and the rest where the core last put them. */
    private get draft(): FillDraft {
        const move = this.moving;
        if (!move) return this.base;
        const answer = this.moved.current ?? this.base;
        const colors = answer.fill.colors.map((color, at) => (answer.stops[at].key === move.key ? move.color : color));
        return { ...answer, fill: { ...this.base.fill, colors } };
    }

    /** The chosen color's place, which Brightness and the spectrum set. */
    public get chosenIndex(): number {
        return Math.min(this.selected, this.fill.colors.length - 1);
    }

    /** The chosen color. */
    public get chosenColor(): BrandColor {
        return this.fill.colors[this.chosenIndex];
    }

    /** The chosen color as the wheel reads it. */
    public get chosen(): ColorWheelPoint {
        return ColorWheelPoint.of(this.chosenColor);
    }

    /** Whether the fill is a gradient, which shows the link. */
    public get isGradient(): boolean {
        return this.fill.colors.length > ColorFillStatics.minimumColors;
    }

    /** Whether the fill is a gradient whose kind runs toward a direction, which the angle knob turns. */
    public get showsDirection(): boolean {
        return this.isGradient && this.fill.kind.takesDirection;
    }

    /** Whether another color fits, as the core keeps a fill's colors. */
    public get canAdd(): boolean {
        return this.fill.colors.length < ColorFillStatics.maximumColors;
    }

    /** Whether a color can go, leaving the fewest a fill holds. */
    public get canRemove(): boolean {
        return this.fill.colors.length > ColorFillStatics.minimumColors;
    }

    /** Whether the handles spring to their places, as a pick does, rather than follow the pointer at once. */
    public get springs(): boolean {
        return this.springing;
    }

    /** Whether moving one color orbits the rest with it. */
    public get isLinked(): boolean {
        return this.linked;
    }

    /** The colors the Brightness track runs through: the chosen color from black to white. */
    public get brightnessTrack(): readonly BrandColor[] {
        const chosen = this.chosen;
        return Array.from(
            { length: metrics.trackSteps + 1 },
            (_, step) => chosen.withLightness(step / metrics.trackSteps).color,
        );
    }

    // #endregion

    // #region Constructors

    /**
     * A copy of `well`'s fill as the core says a popover edits it, which asks
     * `connection`'s core for the colors it adds and hands `flush` the way to
     * hand over what is pending. The well must already hold a fill the core
     * drew.
     */
    public constructor(connection: CoreConnection, well: EditedFill, flush: { current: (() => void) | null }) {
        this.core = connection.core;
        this.well = well;
        const drawn = untrack(() => well.drawn);
        if (!drawn) throw new Error("A color popover opens only on a fill the core has drawn.");
        const colors = drawn.straight.colors;
        this.base = $state.raw({
            fill: drawn.straight,
            stops: colors.map((_, key) => ({ key, placedByCrest: false })),
            nextKey: colors.length,
            shape: null,
        });
        this.handed = drawn.picked;
        this.moved = new FrameAnswer(connection, () =>
            this.moving ? EditedFillDraft({ draft: this.base, edit: this.moving }) : null,
        );
        // Before the well is followed, so what the copy still has to hand over comes first.
        $effect(() => this.handOverSoon(this.fill));
        $effect(() => this.followWell(this.well.drawn?.picked ?? null, this.well.isSettled));
        flush.current = () => this.flush();
        $effect(() => () => this.release(flush));
    }

    // #endregion

    // #region Actions - Colors

    /** Chooses the color at `index`. */
    public choose(index: number): void {
        this.selected = index;
    }

    /**
     * Moves the color at `index` to `color`, which makes it the person's.
     * Linked, the core turns the rest with it. `springs` says the handles
     * spring there, as a pick does, rather than follow the pointer. The one
     * color of a plain fill has nothing to move with it, so the core is not
     * asked.
     */
    public move(color: BrandColor, index: number, springs: boolean): void {
        const stop = this.draft.stops.at(index);
        if (!stop) return;
        this.springing = springs;
        if (!this.isGradient) {
            this.base = { ...this.base, fill: { ...this.base.fill, colors: [color] } };
            return;
        }
        if (this.moving && (this.moving.key !== stop.key || this.moving.linked !== this.linked)) this.keepMove();
        this.moving = MoveFillColor({ key: stop.key, color, linked: this.linked });
        this.moved.ask();
    }

    /** Sets the chosen color's lightness, held short of black and white so it keeps its hue. */
    public brighten(lightness: number): void {
        const held = Math.min(Math.max(lightness, ColorWheelPoint.edgeLightness), 1 - ColorWheelPoint.edgeLightness);
        this.move(this.chosen.withLightness(held).color, this.chosenIndex, false);
    }

    /** Sets the chosen color to `hue`'s, as a spectrum swatch does. */
    public pick(hue: SpectrumHue): void {
        this.move(hue.color, this.chosenIndex, true);
    }

    /** Whether the chosen color looks the same as `hue`'s, allowing for rounding, as the core's colors match. */
    public isPicked(hue: SpectrumHue): boolean {
        const chosen = this.chosenColor;
        const within = BrandColorStatics.matchTolerance;
        return (
            Math.abs(chosen.red - hue.color.red) < within &&
            Math.abs(chosen.green - hue.color.green) < within &&
            Math.abs(chosen.blue - hue.color.blue) < within
        );
    }

    /** Adds a color where Crest's harmony puts it, as the core places it, and chooses it. */
    public async add(): Promise<void> {
        if (!this.canAdd) return;
        await this.apply(AddFillColor(), (made) => {
            this.springing = true;
            this.selected = made.stops.length - 1;
        });
    }

    /** Takes the chosen color out, leaving the rest where they are. */
    public async remove(): Promise<void> {
        if (!this.canRemove) return;
        const index = this.chosenIndex;
        await this.apply(RemoveFillColor({ key: this.draft.stops[index].key }), (made) => {
            this.springing = true;
            this.selected = Math.min(index, made.stops.length - 1);
        });
    }

    /** Turns the gradient toward `degrees`. */
    public turn(degrees: number): void {
        this.springing = false;
        this.base = { ...this.base, fill: { ...this.base.fill, degrees } };
    }

    /** Links or unlinks the colors; the next linked move starts from the colors as they are then. */
    public async toggleLink(): Promise<void> {
        this.linked = !this.linked;
        const settled = await this.settled();
        if (settled?.shape) this.base = { ...settled, shape: null };
    }

    /**
     * Has the core make `edit` once it made those before it, and tells `made`
     * what the copy became. A copy the person changed while the core answered
     * keeps their change, and one the core refuses to edit stays as it is.
     */
    private apply(edit: FillEdit, made: (draft: FillDraft) => void): Promise<void> {
        const applied = this.edits.then(async () => {
            const from = await this.settled();
            if (!from) return;
            let answer: FillDraft;
            try {
                answer = await this.core.query(EditedFillDraft({ draft: from, edit }));
            } catch (error) {
                if (error instanceof CoreRejection) return;
                throw error;
            }
            if (this.base !== from || this.moving) return;
            this.base = answer;
            made(answer);
        });
        this.edits = applied.catch(() => undefined);
        return applied;
    }

    /** The copy once the core has placed the rest round the color that moved, or null when it moved again meanwhile. */
    private async settled(): Promise<FillDraft | null> {
        const move = this.moving;
        if (move) await this.moved.final();
        if (this.moving !== move) return null;
        this.keepMove();
        return this.base;
    }

    /** Keeps the color that moves where it is, with the rest as they stand, so the next change starts from there. */
    private keepMove(): void {
        if (!this.moving) return;
        this.base = this.draft;
        this.moving = null;
        this.moved.end();
    }

    /** Hands the well what is pending at once, as the popover closes, and again once linked colors stand where the core puts them. */
    public flush(): void {
        this.handOver();
        if (this.moving) void this.settled().then(() => this.handOver());
    }

    /** Hands over what is pending as the popover goes, and lets its flush go. */
    private release(flush: { current: (() => void) | null }): void {
        this.flush();
        flush.current = null;
    }

    /** Hands `fill`, as the copy now stands, over at the pace the window keeps, unless the well already draws it. */
    private handOverSoon(fill: ColorFill): void {
        if (!this.drawsSame(fill, this.handed)) untrack(() => this.schedule());
    }

    private handOver(): void {
        if (this.pending !== null) window.clearTimeout(this.pending);
        this.pending = null;
        const fill = this.fill;
        if (this.drawsSame(fill, this.handed)) return;
        this.handed = fill;
        this.well.commit(fill);
    }

    /** Hands the copy over once the pace has passed; waking late slows the pace, waking on time quickens it. */
    private schedule(): void {
        if (this.pending !== null) return;
        const wait = this.pace;
        const asked = performance.now();
        this.pending = window.setTimeout(() => this.commit(wait, asked), wait);
    }

    private commit(wait: number, asked: number): void {
        const late = performance.now() - asked - wait;
        this.pace =
            late > metrics.lateness
                ? Math.min(wait + late, metrics.slowestCommitInterval)
                : Math.max(wait - metrics.paceStep, metrics.commitInterval);
        this.handOver();
    }

    /** Follows the well's fill once the person's last change has reached it. */
    private followWell(incoming: ColorFill | null, settled: boolean): void {
        untrack(() => {
            if (incoming && settled) void this.follow(incoming);
        });
    }

    /**
     * Takes `incoming`, the well's fill as it changed elsewhere, unless it
     * draws the same as the copy, or the copy has a change of its own still
     * on its way to the well.
     */
    private async follow(incoming: ColorFill): Promise<void> {
        if (this.pending !== null || this.drawsSame(this.fill, incoming)) return;
        await this.apply(FollowFill({ fill: incoming }), () => {
            this.handed = incoming;
        });
    }

    /** Whether two fills draw alike: their colors, and for a gradient its kind and direction. */
    private drawsSame(one: ColorFill, other: ColorFill): boolean {
        if (one.colors.length !== other.colors.length) return false;
        if (!one.colors.every((color, at) => this.sameColor(color, other.colors[at]))) return false;
        return (
            one.colors.length === ColorFillStatics.minimumColors ||
            (one.kind === other.kind && Math.abs(one.degrees - other.degrees) <= ColorFillDraft.sameNumber)
        );
    }

    private sameColor(left: BrandColor, right: BrandColor): boolean {
        const same = ColorFillDraft.sameNumber;
        return (
            Math.abs(left.red - right.red) <= same &&
            Math.abs(left.green - right.green) <= same &&
            Math.abs(left.blue - right.blue) <= same
        );
    }

    // #endregion
}
